import argparse
import os
import queue
import struct
import sys
import threading
import time
from datetime import datetime

import serial

MAXR = 1024
SAFE = 960


class Dp:
    def __init__(s, m, nf=False):
        s.m = m
        s.nf = nf
        s.lk = threading.Lock()
        s.lcr = False
        s.hc = 0
        s.db = bytearray()
        s.do = 0

    def feed(s, d):
        if not d:
            return
        with s.lk:
            if s.m == "text":
                s._t(d)
            elif s.m == "hex":
                s._h(d)
            else:
                s._d(d)
            sys.stdout.flush()

    def fp(s):
        if s.nf:
            return
        with s.lk:
            s._fp()

    def _fp(s):
        if s.m == "dump" and s.db:
            s._ln(s.db, s.do)
            s.do += len(s.db)
            s.db.clear()
            sys.stdout.flush()

    def fin(s):
        with s.lk:
            s._fp()
            if s.m == "hex" and s.hc:
                sys.stdout.write("\n")
                s.hc = 0
            sys.stdout.flush()

    def _t(s, d):
        o = []
        for b in d:
            if b == 0x0D:
                o.append("\n")
                s.lcr = True
            elif b == 0x0A:
                if not s.lcr:
                    o.append("\n")
                s.lcr = False
            else:
                s.lcr = False
                o.append(chr(b) if 0x20 <= b <= 0x7E else f"<{b:02X}>")
        sys.stdout.write("".join(o))

    def _h(s, d):
        o = []
        for b in d:
            o.append(f"{b:02X} ")
            s.hc += 1
            if s.hc >= 16:
                o.append("\n")
                s.hc = 0
        sys.stdout.write("".join(o))

    def _d(s, d):
        for b in d:
            s.db.append(b)
            if len(s.db) == 16:
                s._ln(s.db, s.do)
                s.do += 16
                s.db.clear()

    @staticmethod
    def _ln(c, off):
        l = " ".join(f"{b:02X}" for b in c[:8])
        r = " ".join(f"{b:02X}" for b in c[8:])
        a = "".join(chr(b) if 0x20 <= b <= 0x7E else "." for b in c)
        sys.stdout.write(f"{off:04X}: {l:<23}  {r:<23}  |{a}|\n")


def ldp(fn):
    if not os.path.isfile(fn):
        sys.exit(f"Error: File '{fn}' not found.")

    if fn.lower().endswith(".hex"):
        mem = bytearray()
        ad = 0
        with open(fn, "r", encoding="utf-8") as f:
            for n, raw in enumerate(f, start=1):
                ln = raw.split("//")[0].split(";")[0].strip()
                for tk in ln.split():
                    if tk.startswith("@"):
                        try:
                            ad = int(tk[1:], 16)
                        except ValueError:
                            sys.exit(f"Error: Bad address marker '{tk}' on line {n}.")
                        if ad >= MAXR:
                            sys.exit(f"Error: Address @{ad:04X} on line {n} is outside the 512-byte SRAM.")
                    else:
                        try:
                            v = int(tk, 16)
                            if not 0 <= v <= 0xFF:
                                raise ValueError
                        except ValueError:
                            sys.exit(f"Error: Bad hex byte '{tk}' on line {n}.")
                        if ad >= MAXR:
                            sys.exit("Error: Program exceeds 512-byte SRAM limit.")
                        if ad >= len(mem):
                            mem.extend(b"\x00" * (ad - len(mem) + 1))
                        mem[ad] = v
                        ad += 1
        pl = bytes(mem)
    else:
        with open(fn, "rb") as f:
            pl = f.read()

    if len(pl) > MAXR:
        sys.exit(f"Error: Program is {len(pl)} bytes, SRAM holds {MAXR}.")
    if len(pl) > SAFE:
        print(
            f"Warning: {len(pl)} bytes passes 0x1C0. The monitor scratch area and stack "
            "(top 64 bytes) will be overwritten.",
            file=sys.stderr,
        )
    return pl


def phx(sp):
    out = bytearray()
    for tk in sp.strip().split():
        if len(tk) % 2:
            raise ValueError(f"Odd-length hex token '{tk}'")
        for i in range(0, len(tk), 2):
            out.append(int(tk[i:i + 2], 16))
    return bytes(out)


def wr(s, b, cd):
    try:
        if cd > 0:
            for x in b:
                s.write(bytes([x]))
                s.flush()
                time.sleep(cd)
        else:
            s.write(b)
            s.flush()
        return True
    except (serial.SerialException, OSError) as e:
        print(f"\n[Write error: {e}]", file=sys.stderr)
        return False


def rx(s, dp, ev, lf):
    while not ev.is_set():
        try:
            w = s.in_waiting
            d = s.read(w if w > 0 else 1)
            if d:
                if lf is not None:
                    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]
                    hx = " ".join(f"{b:02X}" for b in d)
                    asc = "".join(chr(b) if 0x20 <= b <= 0x7E else "." for b in d)
                    lf.write(f"[{ts}] {hx} | {asc}\n")
                    lf.flush()
                dp.feed(d)
            else:
                dp.fp()
        except (serial.SerialException, OSError) as e:
            if not ev.is_set():
                dp.fin()
                print(f"\n[Serial error: {e}]", file=sys.stderr)
                ev.set()
            break


def kb(q):
    try:
        for ln in sys.stdin:
            q.put(ln)
    except (OSError, ValueError):
        pass
    q.put(None)


def main():
    p = argparse.ArgumentParser(description="Tessera-8 UART Bootloader and Serial Terminal")
    p.add_argument("port", help="Serial port (e.g. /dev/ttyUSB0 or COM3)")
    p.add_argument("file", nargs="?", help="Program file (.bin or $readmemh .hex)")
    p.add_argument("-b", "--baud", type=int, default=57600,
                   help="Baud (default 57600, needs ui[2:1]=01 at 25 MHz)")
    p.add_argument("-m", "--mode", choices=["text", "hex", "dump"], default="text",
                   help="Display mode (default text)")
    p.add_argument("-l", "--log", metavar="LOGFILE", help="Log received bytes with timestamps")
    p.add_argument("--no-load", action="store_true", help="Skip loader, terminal only")
    p.add_argument("--empty", action="store_true", help="Send A5 00 00 (empty load)")
    p.add_argument("--go", action="store_true",
                   help="Send 'G 0000\\r' after load. Needs the Boot ROM monitor. "
                        "Not valid with --empty or --no-load")
    p.add_argument("--wait", type=float, default=0.5, metavar="SEC",
                   help="Seconds to keep listening after stdin ends (default 0.5)")
    p.add_argument("--char-delay", type=float, default=0.0, metavar="SEC",
                   help="Delay between sent characters in terminal/--go (e.g. 0.001)")
    p.add_argument("--no-flush", action="store_true",
                   help="Dump mode: only print full 16-byte rows (partial row on exit)")
    a = p.parse_args()

    if a.go and (a.empty or a.no_load):
        p.error("--go cannot be combined with --empty or --no-load")
    if a.empty and a.no_load:
        p.error("--empty and --no-load cannot be combined")
    if not a.no_load and not a.empty and a.file is None:
        p.error("Provide a program file, or use --empty or --no-load.")
    if a.file and (a.no_load or a.empty):
        print("Warning: program file ignored because of --no-load/--empty.", file=sys.stderr)

    if a.baud == 115200:
        print("Warning: 115200 (ui[2:1]=00) is ~3% off at 25 MHz and may drop bytes. "
              "57600 (ui[2:1]=01) is recommended.", file=sys.stderr)

    pl = b""
    if not a.no_load and not a.empty:
        pl = ldp(a.file)

    lf = None
    if a.log:
        try:
            lf = open(a.log, "a", encoding="utf-8")
            lf.write(f"# session {datetime.now():%Y-%m-%d %H:%M:%S} port={a.port} baud={a.baud}\n")
            lf.flush()
        except OSError as e:
            sys.exit(f"Error opening log '{a.log}': {e}")

    try:
        s = serial.Serial(port=a.port, baudrate=a.baud, bytesize=serial.EIGHTBITS,
                          parity=serial.PARITY_NONE, stopbits=serial.STOPBITS_ONE,
                          timeout=0.05, rtscts=False, dsrdtr=False)
    except serial.SerialException as e:
        if lf:
            lf.close()
        sys.exit(f"Error opening port {a.port}: {e}")

    ev = threading.Event()
    dp = Dp(a.mode, a.no_flush)
    rt = None

    try:
        time.sleep(0.05)
        s.reset_input_buffer()
        s.reset_output_buffer()

        if not a.no_load:
            n = len(pl)
            print(f"Loading {n} byte(s) onto {a.port} at {a.baud} baud "
                  "(chip must have just been reset)...")
            if not wr(s, b"\xA5" + struct.pack("<H", n) + pl, 0):
                sys.exit(1)

            s.timeout = 3.0
            ack = s.read(1)
            s.timeout = 0.05

            if ack != b"\x06":
                got = f"0x{ack.hex().upper()}" if ack else "no response (timeout)"
                print(
                    f"\nError: handshake failed (expected 0x06, got {got}).\n"
                    "Likely causes:\n"
                    "  1. Chip not reset right before running host.py (loader only listens after reset)\n"
                    "  2. Baud strap ui[2:1] does not match --baud (01=57600, 00=115200, 11=9600 at 25 MHz)\n"
                    "  3. TX and RX not crossed between adapter and board\n"
                    "  4. Adapter not set to 3.3 V",
                    file=sys.stderr,
                )
                sys.exit(1)
            print("ACK (0x06) received.")

        rt = threading.Thread(target=rx, args=(s, dp, ev, lf), daemon=True)
        rt.start()

        if a.go:
            time.sleep(0.05)
            if not wr(s, b"G 0000\r", a.char_delay):
                ev.set()

        print(f"Terminal active [mode={a.mode}]. Type text + Enter (sends CR), "
              "':x 41 42' sends raw hex bytes (lines starting with ':x ' are always hex), "
              "Ctrl+C to exit.")

        q = queue.Queue()
        threading.Thread(target=kb, args=(q,), daemon=True).start()

        while not ev.is_set():
            try:
                ln = q.get(timeout=0.1)
            except queue.Empty:
                continue
            if ln is None:
                t0 = time.time()
                while not ev.is_set() and time.time() - t0 < a.wait:
                    time.sleep(0.05)
                break
            st = ln.rstrip("\r\n")
            if st.startswith(":x "):
                try:
                    raw = phx(st[3:])
                except ValueError as e:
                    print(f"[Invalid hex input: {e}]", file=sys.stderr)
                    continue
            else:
                raw = st.encode("ascii", errors="replace") + b"\r"
            if not wr(s, raw, a.char_delay):
                ev.set()

    except KeyboardInterrupt:
        pass
    finally:
        ev.set()
        if rt is not None:
            rt.join(timeout=0.5)
        dp.fin()
        try:
            if s.is_open:
                s.close()
        except (serial.SerialException, OSError):
            pass
        if lf is not None:
            lf.close()
        print("\n[Disconnected]")


if __name__ == "__main__":
    main()
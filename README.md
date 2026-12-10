![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# Voxel8

Voxel8 is a small programmable 8-bit CPU designed for Tiny Tapeout. Programs are written on a PC, assembled via `tools/asm.py`, and streamed over a serial (UART) link into on-chip SRAM. The processor includes an 8-bit hardware multiplier and divider, 512 bytes of SRAM for code, data, and stack, and memory-mapped peripherals (GPIO, timer with PWM, SPI master, and I2C master).

The design runs at 25 MHz on a 3x4 Tiny Tapeout tile footprint. Refer to `isa.txt` for full encoding details.

---

## Architecture Overview

- **CPU core:** Multi-cycle, single clock (`25 MHz`), single reset, no interrupts. Registers: `A`, `B`, `H`, `L` (8-bit), `SP` and `PC` (16-bit), flags `Z`, `C`, `N`, `V`. `H:L` operates as a 16-bit memory pointer.
- **ALU, multiplier, divider:** Addition, subtraction, bitwise logic, shifts, and signed arithmetic. `MUL` and `DIV` are 8-bit operations taking 8 cycles each.
- **SRAM:** Single `512 x 8` macro mapped to `0x0000`–`0x01FF`.
- **UART loader:** Holds the CPU in reset after power-up/reset, receives a program image over UART, writes it into SRAM starting at `0x0000`, and releases the CPU.
- **UART:** 8N1 framing with baud rate selected via two strap pins (`ui[2:1]`).
- **Peripherals:** Memory-mapped GPIO, timer/PWM, SPI master, and I2C master.
- **Input synchronization:** All external inputs pass through two-flop synchronizers.

### Reset & Boot Sequence

After reset, the CPU is held in reset (`uo[1]` high) while the UART loader waits for an incoming program. Once upload completes, the loader drives `uo[1]` low and releases the CPU with `PC = 0x0000` and `SP = 0x01FF` (stack grows downward). To load a new program, reset the chip.

### UART Loader Protocol

1. Send sync byte `0xA5` (any bytes received prior to `0xA5` are ignored).
2. Send program length in bytes as a 2-byte little-endian integer (low byte first).
3. Send the program bytes, which are written sequentially into SRAM starting at `0x0000` (bytes beyond 512 are accepted over UART and dropped).
4. The chip replies with `0x06` (`ACK`), drives `uo[1]` low, and starts executing from `0x0000`. A length of `0` returns `0x06` immediately and runs existing SRAM contents.

---

## Memory Map

Reads from unmapped addresses return `0x00`.

| Address | Register / Region | Description |
| :--- | :--- | :--- |
| `0x0000`–`0x01FF` | SRAM | Unified code, data, and stack (`SP` initializes to `0x01FF`) |
| `0xFF00` | `UART_DATA` | Read returns received byte and clears RX ready; write transmits a byte |
| `0xFF01` | `UART_STAT` | Read-only: bit 0 = RX ready, bit 1 = TX ready |
| `0xFF02` | `GPIO_OUT` | Bits `5:0` drive `uo[7:2]` (bits `7:6` unused) |
| `0xFF03` | `GPIO_IN` | Read-only: bits `4:0` reflect `ui[7:3]` (bits `7:5` read `0`) |
| `0xFF04`–`0xFF05` | `CYCLE_CNT` | Free-running 16-bit cycle counter, low byte (`0xFF04`) and high byte (`0xFF05`), read-only |
| `0xFF06` | `UIO_OUT` | Output value for `uio` pins configured as GPIO |
| `0xFF07` | `UIO_DIR` | Direction per `uio` pin (`1` = output, `0` = input) |
| `0xFF08` | `UIO_IN` | Read-only synchronized input level of all 8 `uio` pins |
| `0xFF10`–`0xFF17` | Timer / PWM | 16-bit timer and PWM control registers |
| `0xFF20`–`0xFF22` | I2C | Software-sequenced I2C master registers |
| `0xFF30`–`0xFF32` | SPI | Mode 0 SPI master registers |

---

## Instruction Set

Instructions are 1 byte, 2 bytes (8-bit immediate), or 3 bytes (16-bit little-endian address). `r` denotes `A`, `B`, `H`, or `L`.

| Group | Mnemonics & Opcodes (Hex) |
| :--- | :--- |
| **Move** | `LDI r, imm8` (`10`–`13`), `MOV rd, rs` (`40`–`4F`) |
| **ALU (`A` with `B`)** | `ADD` (`20`), `SUB` (`21`), `AND` (`22`), `OR` (`23`), `XOR` (`24`), `CMP` (`25`), `ADC` (`26`), `SBC` (`27`) |
| **ALU (Immediate)** | `ADDI` (`28`), `CMPI` (`29`) |
| **ALU (`A` only)** | `INC` (`30`), `DEC` (`31`), `NOT` (`32`), `SHL` (`33`), `SHR` (`34`), `NEG` (`35`), `SAR` (`36`) |
| **Mul / Div** | `MUL` (`38`), `DIV` (`39`) |
| **Memory** | `LD A, [abs16]` (`50`), `ST [abs16], A` (`51`), `LD A, [HL]` (`52`), `ST [HL], A` (`53`), `INC HL` (`54`), `DEC HL` (`55`) |
| **Stack & Calls** | `PUSH A` (`58`), `POP A` (`59`), `CALL` (`5A`), `RET` (`5B`) |
| **Branch** | `JMP` (`60`), `JZ` (`61`), `JNZ` (`62`), `JC` (`63`), `JNC` (`64`), `JLT` (`65`), `JGE` (`66`) |
| **System** | `NOP` (`00`), `HLT` (`01`), `EXEC` (`67`) |

- **`MUL` (`0x38`):** Computes `{H, L} = A * B` (8 cycles); sets carry `C` if `H != 0`.
- **`DIV` (`0x39`):** Computes `L = A / B` and `H = A mod B` (8 cycles); updates `Z` and `N` from quotient while preserving `A` and `B`.
- **Divide-by-zero trap:** Sets quotient `L = 0xFF`, remainder `H = A`, sets carry `C = 1`, and transmits `dumbass\r\n` over UART.
- **`EXEC` (`0x67`):** Transmits the chip's signature string (`Voxel8v1/Vox/AtCh\r\n`) over UART.

---

## Peripherals

### UART Baud Rate (`ui[2:1]`)

Set by `BAUD_SEL[1:0]` (`ui[2:1]`) at 25 MHz:

| `BAUD_SEL[1:0]` | Actual Baud Rate | Standard Target |
| :--- | :--- | :--- |
| `00` | ~111,600 | 115200 |
| `01` | ~57,900 | 57600 (recommended) |
| `10` | ~74,400 | — |
| `11` | ~9,590 | 9600 |

### Timer / PWM (`0xFF10`–`0xFF17`)

The counter counts from `0` up to `Top`. When PWM is enabled, `uo[7]` is driven high while `Counter < Compare`.

| Address | Register | Description |
| :--- | :--- | :--- |
| `0xFF10`–`0xFF11` | `CNT_L`, `CNT_H` | 16-bit counter (any write resets counter to `0`) |
| `0xFF12`–`0xFF13` | `TOP_L`, `TOP_H` | 16-bit top value (resets to `0xFFFF`) |
| `0xFF14`–`0xFF15` | `CMP_L`, `CMP_H` | 16-bit PWM compare threshold |
| `0xFF16` | `TMR_CTRL` | Bit 0 = timer enable, bit 1 = PWM enable; bit 7 = overflow flag (read) / write `1` to clear |
| `0xFF17` | `TMR_PSC` | Prescaler: counter increments every `(prescaler + 1)` system clocks |

### SPI Master (`0xFF30`–`0xFF32`)

Mode 0, MSB first, with software-controlled chip select. Because `SPI_CTRL` has distinct read and write bit layouts, write full control bytes rather than using read-modify-write. `SPI_DIV` resets to `0` (`12.5 MHz` SCK); set it to `7` or higher (`<= 1.56 MHz`) for standard external flash/peripherals.

| Address | Register | Description |
| :--- | :--- | :--- |
| `0xFF30` | `SPI_DATA` | Write starts an 8-bit transfer; read returns last received byte |
| `0xFF31` | `SPI_CTRL` | **Write:** bit 0 = SPI enable, bit 1 = CS level. **Read:** bit 0 = enable, bit 1 = busy, bit 2 = CS level |
| `0xFF32` | `SPI_DIV` | Clock divider: `SCK = 25 MHz / (2 * (divider + 1))` |

### I2C Master (`0xFF20`–`0xFF22`)

Software-sequenced I2C master using open-drain signaling on `uio[1:0]` (external pull-up resistors required on `SDA` and `SCL`).

| Address | Register | Description |
| :--- | :--- | :--- |
| `0xFF20` | `I2C_DATA` | Write transmits a byte; read returns byte captured during a read command |
| `0xFF21` | `I2C_CTRL` | **Write:** bit 0 = I2C enable, bit 1 = START, bit 2 = STOP, bit 3 = read byte, bit 4 = ACK level after read. **Read:** bit 0 = enable, bit 1 = busy, bit 2 = no-ACK error |
| `0xFF22` | `I2C_DIV` | Clock divider: `SCL = 25 MHz / (4 * (divider + 1))` |

---

## Pinout

| Pin | Name | Direction | Purpose |
| :--- | :--- | :--- | :--- |
| `ui[0]` | `UART_RX` | Input | Serial input (bootloader and console) |
| `ui[2:1]` | `BAUD_SEL[1:0]` | Input | UART baud rate strap |
| `ui[7:3]` | `GPIO_IN[4:0]` | Input | General-purpose inputs |
| `uo[0]` | `UART_TX` | Output | Serial output |
| `uo[1]` | `HALT_LOAD` | Output | High while bootloader is waiting or CPU has executed `HLT`; low while running |
| `uo[6:2]` | `GPIO_OUT[4:0]` | Output | General-purpose outputs |
| `uo[7]` | `GPIO_OUT5_PWM` | Output | GPIO output 5, or PWM output when PWM is enabled |
| `uio[0]` | `I2C_SDA` | Bidir | I2C data (GPIO when I2C is disabled) |
| `uio[1]` | `I2C_SCL` | Bidir | I2C clock (GPIO when I2C is disabled) |
| `uio[2]` | `SPI_SCK` | Bidir | SPI clock (GPIO when SPI is disabled) |
| `uio[3]` | `SPI_MOSI` | Bidir | SPI data out (GPIO when SPI is disabled) |
| `uio[4]` | `SPI_MISO` | Bidir | SPI data in (GPIO when SPI is disabled) |
| `uio[5]` | `SPI_CS` | Bidir | SPI chip select (GPIO when SPI is disabled) |
| `uio[7:6]` | `GPIO6`, `GPIO7` | Bidir | General-purpose bidirectional pins |

---

## Tooling & How to Test

### Hardware / UART Upload (`tools/asm.py` & `tools/host.py`)

1. Connect a 3.3 V USB-serial adapter: adapter TX to `ui[0]`, adapter RX to `uo[0]`, and common ground.
2. Set `ui[2:1]` to `01` to select 57600 baud.
3. Reset the chip (`uo[1]` goes high to indicate the loader is waiting).
4. Assemble your `.asm` file and upload the binary via `tools/host.py`:
   ```bash
   python3 tools/asm.py prog.asm prog.bin
   python3 tools/host.py /dev/ttyACM0 prog.bin
   ```
5. The chip replies with `0x06`, drives `uo[1]` low, and runs from `0x0000`. UART output appears on `uo[0]`, and `HLT` drives `uo[1]` high again.

### RTL Simulation (`systb`)

```bash
# Assemble hex image and run system testbench
python3 tools/asm.py tools/prog.asm test/p.hex
iverilog -g2012 -s systb -o test/systb.vvp test/systb.v src/*.v && vvp test/systb.vvp
```

---

## Example Programs

### Example 1: Divide by Zero, then `EXEC`

```asm
LDI A, 81
LDI B, 00
DIV
EXEC
HLT
```

Streaming `A5 07 00 10 51 11 00 39 67 01` returns `0x06` (`ACK`), prints `dumbass\r\n` from the divide-by-zero trap, prints `Voxel8v1/Vox/AtCh\r\n` from `EXEC`, and halts (`uo[1]` high).

![](docs/out1.png)

### Example 2: Stack-Heavy Program (Recursive Fibonacci)

```asm
LDI A, 10
CALL FIB
ST 0xFF02
ST 0xFF00
HLT

FIB:
CMPI 2
JLT FIB_RET
PUSH A
DEC A
CALL FIB
MOV B, A
POP A
ADDI -2
MOV H, A
MOV A, B
PUSH A
MOV A, H
CALL FIB
MOV B, A
POP A
ADD
FIB_RET:
RET
```

![](docs/out2.png)

During the first 7.0 ms, 40 bytes (`A5`, length `25 00`, and 37 program bytes) load over `ui[0]` at 57600 baud (`ui[1]` high), while `uo[1]` (`HALT_LOAD`) stays high holding the CPU in reset and `uo[0]` (`UART_TX`) idles high (`uo_out = 03`). At 7.0 ms, the loader sends ACK (`0x06`) on `uo[0]` and drops `uo[1]` to release the CPU, which runs ~177 recursive `fib` calls over 0.4 ms before outputting 55 (`0x37`, ASCII `'7'`) on GPIO `uo[7:2]` (`110111`) and UART `uo[0]` and halting (`uo[1]` high) at 7.4 ms.

---

## Chip Layout & Roadmap

![](docs/layout.png)

- **Current:** Single `512x8` GF180MCU SRAM macro (`512 B` total on-chip memory).
- **In Progress:** Integrating a second `512x8` SRAM macro to expand on-chip memory to 1 KB.

## FPGA Testing
All tests were run on [iCE40UP5K FPGA emulation boards](https://tinytapeout.fpgas.online) online.

### UART Testing
I ran my legacy `div_by_0` program after a lot of UART debugging, and it worked. Every test that followed depended on this step to confirm that the CPU could respond properly.
![](docs/uart.png)

### ALU Testing
With UART running, I tested a basic arithmetic problem (`25 + 40 - 12`), and the CPU solved it flawlessly, which I am very proud of (`0x35` is hexadecimal for `53`).
![](docs/alu.png)

### SPI Testing
Next, I tested the SPI master. The first test verified the SPI clock divider and status registers by writing different values and reading them back. The expected UART output was `0007ff01050405`, representing divider values `0x00`, `0x07`, and `0xFF`, followed by SPI status values `0x01`, `0x05`, `0x04`, and `0x05`. This confirmed register read/write functionality and basic SPI status reporting.
![](docs/spi2.png)

Next, I tested whether the SPI controller could receive data through its MISO input pin (`uio[4]`). With MISO held LOW, the received byte was `0x00` (`00000000`); with MISO held HIGH, it was `0xFF` (`11111111`). This verified that the controller can sample the MISO pin and convert its input into an 8-bit received value.
![](docs/spi1.png)

With an online FPGA and no slave device, this was all I could manage.

### I2C Testing
Next, I tested the I2C controller's START and STOP operations by enabling I2C and reading the status register at `0xFF21` after each operation. Both returned `0x01`, indicating that I2C was enabled, the controller was not busy, and no ACK error occurred. This was all I could do without a physical board or a slave device.
![](docs/i2c.png)

### PWM Testing
I configured the timer with `TOP = 19`, `Compare = 10`, `Prescaler = 0`, and `Control = 3` to enable PWM at an approximately 50% duty cycle. Observing the PWM signal on `uo_out[7]` confirmed that the output successfully toggles HIGH and LOW.
![](docs/pwm.png)

## External Hardware

- 3.3 V USB-serial adapter or USB-UART bridge
- Optional SPI flash on `uio[5:2]`
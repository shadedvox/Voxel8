import serial, sys
s = serial.Serial(sys.argv[1], 57600)
while s.read(1) != b'\xA5': pass
n = int.from_bytes(s.read(2), 'little')
print("len", n, "payload", s.read(n).hex(' '), flush=True)
s.write(b'\x06')
s.write(b'BOOT\r\n>')
while True:
    s.write(s.read(1))

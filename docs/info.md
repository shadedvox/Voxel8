<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

Voxel8 is a small programmable CPU. An assembly program is written on a PC, converted to machine code via `asm.py`, and then sent to the CPU over UART. The CPU features hardware multiply and divide, 512 bytes of SRAM for code, data, and stack, and several peripherals: GPIO, a timer with PWM, an SPI master, and an I2C master. The chip runs at 25 MHz and occupies 3x4 tiles.

Refer to `isa.txt` for the full instruction set.

## How to test

1. Connect a 3.3 V USB-serial adapter: its TX to `ui[0]`, its RX to `uo[0]`, and ground.
2. Set `ui[2:1]` to `01` to select 57600 baud (the recommended baud rate for this CPU).
3. Reset the chip. `uo[1]` goes high, indicating that the loader is waiting.
4. Send `0xA5`, the program length (2 bytes, little-endian), and then the program bytes. The chip responds with `0x06` and starts running, driving `uo[1]` low.
5. Any UART output printed by the program appears on `uo[0]`. Executing `HLT` drives `uo[1]` high again.

### Example 1: Divide by zero, then `EXEC`
```asm
LDI A, 81
LDI B, 00
DIV
EXEC
HLT
```

#### Expected output
![](out1.png)

### Example 2: Stack-heavy program (Fibonacci sequence)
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

#### Expected output
![](out2.png)

During the first 7.0 ms, 40 bytes (`A5`, length `25 00`, and 37 program bytes) load over `ui[0]` at 57600 baud (`ui[1]` high), while `uo[1]` (`HALT_LOAD`) stays high holding the CPU in reset and `uo[0]` (`UART_TX`) idles high (`uo_out = 03`). At 7.0 ms, the loader sends ACK (`0x06`) on `uo[0]` and drops `uo[1]` to release the CPU, which runs ~177 recursive `fib` calls over 0.4 ms before outputting 55 (`0x37`, ASCII `'7'`) on GPIO `uo[7:2]` (`110111`) and UART `uo[0]` and halting (`uo[1]` high) at 7.4 ms.

## Chip layout

![](layout.png)

Currently, I am working on adding a second 512x8 SRAM macro for a total of 1 KB of on-chip SRAM.

## External hardware

- A 3.3 V USB-serial adapter or USB-UART bridge
- SPI flash on `uio[5:2]`
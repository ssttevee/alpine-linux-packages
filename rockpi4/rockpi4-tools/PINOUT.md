# ROCK Pi 4B+ header reference

Run `rockpi-pinout` without arguments. It prints a static diagram, even on
another computer. It does not detect the board, inspect pin modes, claim GPIOs
or configure overlays. `-h` and `--help` print usage. Other arguments exit 2.

Read each row as a physical pair, odd on the left and even on the right.
Locate pin 1 on the **unpowered** board before matching the diagram. Numbers
are header positions, not Linux GPIO or bus numbers. `/` separates alternative
functions; `-` means Radxa lists no alternate function. Only one function
can use a pin at a time.[1] Check the actual model and revision: for example,
the archived ROCK 4C+ v1.0/v1.1 table differs on pins 12, 13, 36, 38 and 40.[2]

## Before wiring

Radxa specifies these default levels and tolerances.[1][2] Do not use the
tolerance as a target voltage. Never apply 5 V to a signal pin.

| Signal | Default | Published tolerance |
| --- | ---: | ---: |
| Pin 26, ADC_IN0 (analog, not GPIO) | 1.8 V | 1.98 V |
| Pin 32, GPIO3_C0 | 3.3 V | 3.465 V |
| All other GPIOs | 3.0 V | 3.14 V |

Pins 3, 5, 27, 28, 29 and 31 have 4.7 kΩ pull-ups to 3.0 V.[1]
Do not add pull-ups to 3.3 V or 5 V. Reserve 8/10 for the UART2 console
(board TX/RX respectively). Pins 19/21/23/24 share the SPI flash wiring;
Radxa notes fitted flash from v1.4 and UART4 pin reuse.[1] Leave those pins
alone. The diagram shows routing, not permission to use an interface.

## Optional boot overlays

Checked against `rockpi4-image` revision `e342b9a1015559c6c8eadb5f4d7bddf72050b504`,
`OVERLAYS.md`, `overlays/<name>.dts` and `test-overlay-dtb.sh`. These are
source examples, not installed or enabled by this command. Each only sets
`status = "okay"` on an existing controller, relying on the base DTB for muxing.

| Source | Controller | Physical assignments and conflicts |
| --- | --- | --- |
| `i2c7` | `/i2c@ff160000` | 3 SDA, 5 SCL |
| `i2c2` | `/i2c@ff120000` | 27 SDA, 28 SCL (Radxa CLK); check add-on ID EEPROM |
| `pwm0` | `/pwm@ff420000` | 11; conflicts with VOP PWM |
| `pwm1` | `/pwm@ff420010` | 13; conflicts with UART HDCP pin group |
| `spi2` | `/spi@ff1e0000` | 7 CLK (MIPI CSI), 29 MOSI and 31 MISO (I2C6), 33 CS0 |

Do not combine SPI2 with camera wiring or I2C6. SPI2 adds no slave or
`/dev/spidev*` device. PWM needs a consumer to generate a waveform. U-Boot
won't detect pin conflicts. Check the exact DTB and peripheral requirements
separately; `sh test-pinout.sh` checks only the offline reference and CLI.

## Sources

[1] https://docs.radxa.com/en/rock4/hardware/rock4-gpio
[2] https://wiki.radxa.com/Rock4/hardware/gpio

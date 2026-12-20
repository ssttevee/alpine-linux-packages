#!/bin/sh
set -eu
cd "$(dirname "$0")"
fail() { echo "pinout: $*" >&2; exit 1; }
out=$(PATH=/nonexistent /bin/sh ./rockpi-pinout)
# Walk physical pins in order, checking the two columns independently of spacing.
printf '%s\n' "$out" | awk '
BEGIN {
    split("+3.3V +5V GPIO2_A7 +5V GPIO2_B0 GND GPIO2_B3 GPIO4_C4 GND GPIO4_C3 " \
          "GPIO4_C2 GPIO4_A3 GPIO4_C6 GND GPIO4_C5 GPIO4_D2 +3.3V GPIO4_D4 GPIO1_B0 GND " \
          "GPIO1_A7 GPIO4_D5 GPIO1_B1 GPIO1_B2 GND ADC_IN0 GPIO2_A0 GPIO2_A1 GPIO2_B2 GND " \
          "GPIO2_B1 GPIO3_C0 GPIO2_B4 GND GPIO4_A5 GPIO4_A4 GPIO4_D6 GPIO4_A6 GND GPIO4_A7", pin)
}
length > 79 { exit 1 }
$1 ~ /^[0-9]+$/ {
    if ($1 != ++n || $2 != pin[n] || $4 != "|" || $5 != ++n || $6 != pin[n] || NF != 7) exit 1
}
END { if (n != 40) exit 1 }
' || fail 'expected 20 odd/even rows with Radxa physical pin assignments, width <= 79'

for note in 'ROCK Pi 4B+ only' 'physical' 'not live' 'Power off' \
    '3.0 V' '32 GPIO3_C0: 3.3 V' '26 ADC_IN0: 1.8 V' 'No 5 V' \
    '3/5/27/28/29/31: 4.7 kOhm' '8/10 UART2 console' '19/21/23/24 SPI flash' \
    'source only' 'i2c7: 3/5' 'i2c2: 27/28' 'pwm0: 11' 'pwm1: 13' \
    'spi2: 7/29/31/33' 'MIPI CSI' 'I2C6' 'no spidev'; do
    case $out in *"$note"*) ;; *) fail "missing: $note";; esac
done

for opt in -h --help; do
    case $(sh ./rockpi-pinout "$opt") in 'Usage: rockpi-pinout'*) ;; *) fail "$opt";; esac
done
for arg in --enable 8 ''; do
    rc=0
    msg=$(sh ./rockpi-pinout "$arg" 2>&1) || rc=$?
    [ "$rc" = 2 ] && [ "$msg" = 'Usage: rockpi-pinout [-h|--help]' ] || fail "invalid argument: $arg"
done
if sh ./rockpi-pinout --help extra >/dev/null 2>&1; then fail 'extra argument'; fi
echo 'pinout: OK'

#!/bin/sh
# Run in the test container with a synthetic ALSA control device only.
set -eu
ucm() {
	MODEL="$model" LD_PRELOAD=/mock.so alsaucm -c hw:Analog "$@"
}
for model in radxa-RadxaROCKPi4B radxa-RadxaROCKPi4A; do
	echo "Checking $model"
	ucm list _verbs set _verb HiFi list _devices get PlaybackPCM/Headphones \
		get JackControl/Headphones get PlaybackChannels/Headphones > /actual
	diff -u - /actual <<'EXPECTED'
  0: HiFi
    Stereo playback
  0: Headphones
    Headphones
  PlaybackPCM/Headphones=_ucm0001.hw:Analog,0
  JackControl/Headphones=Headphones Jack
  PlaybackChannels/Headphones=2
EXPECTED
	ucm set _verb HiFi set _enadev Headphones list1 _enadevs set _disdev Headphones > /actual
	diff -u - /actual <<'EXPECTED'
DAC Playback Volume 108,108
Headphone Mixer Volume 0,0
Headphone Playback Volume 3,3
Left Headphone Mixer Left DAC Switch 1,0
Right Headphone Mixer Right DAC Switch 1,0
  0: Headphones
Left Headphone Mixer Left DAC Switch 0,0
Right Headphone Mixer Right DAC Switch 0,0
EXPECTED
done
model=radxa-RadxaROCKPi4C
if ucm list _verbs 2>/dev/null; then
	echo 'Unexpected profile for unrelated Analog card' >&2
	exit 1
fi

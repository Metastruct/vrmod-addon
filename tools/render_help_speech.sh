#!/bin/bash
# Renders the spoken help in sound/vrmod/help with espeak-ng. Needs espeak-ng and ffmpeg.
set -e
cd "$(dirname "$0")/../sound/vrmod/help"
render() {
	espeak-ng -v en-us -s 200 --stdout "$2" | ffmpeg -loglevel error -y -i - -ac 1 -ar 44100 -c:a libvorbis -q:a 3 "$1.ogg"
}
render fbt_calibration "Let's set up full body tracking. \
Stand inside the T posed model, and face the same way. \
Line up your head, waist and feet with it. The white boxes are your trackers. \
Then hold still, and pull both triggers."

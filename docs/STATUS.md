# Status, 25 December 2026

Version 0.1.4. The Mac app is complete enough to ride with. It has been ridden only with a simulated trainer.

## Checked

- 159 package tests and 4 relay tests pass.
- Leaving the Garage or a ride while the graphics chip is still drawing no longer stops the app (it did in 0.1). About 170 fast screen changes in a row ran without a fault, and memory settled each time.
- A ride is written down every second. In the running app it came back after a hard kill, a full disk, a folder that refused the save and a second copy of the app. Rides shorter than a minute are not kept.
- Damaged ride, settings, road and workout files: the app opens, rebuilds what it can and sets the rest aside in `Kept`.
- Random bytes into every file reader, sensor reader and network reader, and impossible sensor values for thousands of steps.
- A group ride whose connection dropped three times stayed the same ride.
- Updating from inside the app, against a server on the same Mac: a good update replaced the app and restarted it. A changed
  download, a cut-off one, a folder that can't be written to and a ride under way each left the old version as it was.
- The Chattanooga Half road against 134,889 laser echoes on the riding line: the median difference in height is 3.5 cm, and 93% are within
  10 cm. The road was built from the same survey, so this checks the building of it, not the survey.
- Drawing time on the Chattanooga road, same Mac, at 1440p: 14 to 18 ms a frame.
- Rider form is tested for both bodies: still hips, knee angles of a bike fit, soft elbows with hands on the bars in seven positions, feet on the pedals.
- Fifteen postures and nine hand close-ups looked at for each rider, against photographs of cyclists.
- Every Mac screen looked at in the running app. Finding places, crash recovery and the after-ride page work.
- Two copies of the app on one Mac rode the same workout, each at their own watts, one second apart.
- With all drawing stopped for 24 seconds, the ride and the held watts carried on.
- A FIT file from the app reads cleanly in an independent parser.
- Drawing time on an M5 Pro at 2880×1800, best quality: 8.5 to 12.3 ms a frame on the five roads timed, with four riders. 4.4 to 6.6 ms at 1920×1200, light.
- iPhone layout, upright and on its side, in the simulator.

## Not checked

- The real roads by someone who has ridden them. The Chattanooga course is the one of 2026. Spectators, aid stations and most fences are placed by rule, and house fronts and kinds of tree are guesses.
- An update of a copy that macOS has just let through Gatekeeper.
- The answers to "End this ride?" and "Your ride isn't on the disk yet" by hand. The first question appears, and recording goes on behind it.
- A real ride of several hours on screen. The longest was eight minutes; eight hours were simulated in a test.
- Any real trainer, strap, pedals or shifter.
- A real Strava upload, or a Garmin Connect import.
- The phone shifter from a real phone.
- Two homes through a deployed relay.
- The 3D picture on any iPhone or iPad. The simulator can't draw it: it lacks indirect drawing. iPad layout wasn't looked at.
- Older Macs. Only an M5 Pro was available.
- The sound, by ear. Its levels, click rates and pitch were measured, and the freehubs were compared with a recording of a real one.
- Zwift Click message details, written from memory.

## Ideas left

Voice in group rides · slim strip window over other apps · the dial as its own activity · dual recording ·
importing Zwift workouts and old FIT files · a bike light at night.

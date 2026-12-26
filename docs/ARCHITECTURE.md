# Architecture

The app is a thin layer over a Swift package. Nothing in the package knows about the screens.

| Part | Job | Knows about |
| --- | --- | --- |
| `RideCore` | Physics, ERG, heart rate control, workouts, roads, places, game, FIT files | nothing |
| `SensorKit` | Bluetooth, Direct Connect, trainer control, phone shifter, simulated trainer | RideCore |
| `GroupRide` | Rooms, shared clock, relay | RideCore |
| `ShareKit` | Strava, new versions of the app | RideCore |
| `WorldKit` | Turns a road into ground, places and scenery | RideCore |
| `RenderKit` | Metal renderer, rider and bike | RideCore, WorldKit |
| `SoundKit` | What a ride sounds like: bike, road, air, animals, people, cars | RideCore |
| `App/` | SwiftUI screens, storage, playing the sound | all |

## Rules worth keeping

- **`RideSession` owns the ride.** It moves in steps of at most a tenth of a second, driven by the frames. When no frames come, a
  timer takes over, so a stalled picture never stops the workout or the load.
- **Trainers sit behind `TrainerDriver`.** A new protocol is a new driver.
- **Multiplayer sits behind `RideTransport`.** Riders send position and power five times a second; the relay only passes
  messages on. A bigger service would split rooms over many relays and send each rider only their neighbours.
  Write a new transport and nothing else changes.
- **Rides are saved as they happen.** After a crash the ride comes back, marked "(recovered)".
- **Everything in the game is worked out from saved rides.** There is no separate score to lose or cheat.
- **Simulated riders are always labelled "sim".**

## Rides and updates

- Every second of a ride goes to a journal in `Journals/` before anything else happens with it. The journal is removed only
  after the finished ride has been written and read back. A journal found at launch becomes a ride.
- Nothing that was damaged or deleted is thrown away: it moves to `Kept/`, `Deleted/` or the Trash.
- `App/Updater.swift` and `ShareKit/Update.swift` replace the app with the newest GitHub release, only when asked and never
  during a ride. The zip must match the SHA-256 that GitHub lists, and hold a sealed Switchback of the promised version. The two
  apps are exchanged in one rename. The trust is in GitHub and HTTPS, the same as for a download by hand.
- A release needs the tag `v` + `MARKETING_VERSION`, and the file name `Switchback-mac.zip`. The app shows the notes up to `## Install`.

## Picture

One Metal function gives the height of the ground. Compute shaders fill nine nested height maps from it around the camera.
Trees and grass are placed and culled on the GPU. Each of the four shadow maps has its own tree list; the two far ones take
turns. MetalFX rebuilds the full resolution.

On Automatic, the app watches for missed frames and steps down high, balanced, light, least, then 30 frames a second.
It never steps back up during a ride.

`FrameU` in `Landscape.swift` and `Frame` in `1_common.metal` must match field for field. So must `CullU` in
`Renderer.swift` and `4_models.metal`.

## Tools

- `swift run -c release switchback-shot ROAD out.png at=KM hour=H cam=chase|low|high q=high` draws one picture and times it.
- `tools/check-shaders.sh` compiles the shaders and prints errors.
- `tools/pictures.py` takes every picture in `screenshots/` from the app itself and writes the page there. New roads get in by themselves. `tools/release.sh` refuses to make a release while the pictures belong to older code, and a test fails if a road has no picture. It needs a Mac with a screen, so it runs before a release and not on GitHub.
- `tools/blender/build.sh` rebuilds every model and texture. The results are already in `Assets/`.
- `SWITCHBACK_DEMO=ride|atlas|garage|after` opens a screen with a simulated trainer. Set `SWITCHBACK_HOME` to a spare folder with it.

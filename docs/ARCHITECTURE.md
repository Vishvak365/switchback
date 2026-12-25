# Architecture

The app is a thin layer over a Swift package. Nothing in the package knows about the screens.

| Part | Job | Knows about |
| --- | --- | --- |
| `RideCore` | Physics, ERG, heart rate control, workouts, roads, places, game, FIT files | nothing |
| `SensorKit` | Bluetooth, Direct Connect, trainer control, phone shifter, simulated trainer | RideCore |
| `GroupRide` | Rooms, shared clock, relay | RideCore |
| `ShareKit` | Strava | RideCore |
| `WorldKit` | Turns a road into ground, places and scenery | RideCore |
| `RenderKit` | Metal renderer, rider and bike | RideCore, WorldKit |
| `App/` | SwiftUI screens, sound, storage | all |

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
- `tools/blender/build.sh` rebuilds every model and texture. The results are already in `Assets/`.
- `SWITCHBACK_DEMO=ride|atlas|garage|after` opens a screen with a simulated trainer. Set `SWITCHBACK_HOME` to a spare folder with it.

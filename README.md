# Switchback

An open-source indoor cycling app for the Mac, with an iPad and iPhone version from the same code.
It drives your trainer, reads your sensors, and gives you roads worth riding. It works fully offline.
No account, no subscription.

[![Switchback trailer](docs/pictures/trailer.jpg)](trailer/Switchback-trailer-phone.mp4)

**[Watch the trailer](trailer/Switchback-trailer-phone.mp4)** (1:46, sound on). It was all filmed in the app and its own engine, and the sound under the music is the app's too.
The riders, watts and heart rate are simulated.

| | |
| --- | --- |
| ![TV view with watts and heart rate next to the rider](docs/pictures/tv.jpg) | ![Riding by heart rate](docs/pictures/heart.jpg) |
| ![Finding a lighthouse](docs/pictures/lighthouse.jpg) | ![The garage](docs/pictures/garage.jpg) |

**New: you hear where you are.** Stop pedalling and the freehub takes over, with one click for every tooth that passes: a disc wheel booms, a greased gravel hub purrs, an old steel hub ticks.
Tyres sound different on smooth tarmac, patched farm roads, snow, wet roads and bridges. Around you are real field recordings: the birds, frogs, crickets, sheep and elk of each landscape, by season and hour.
They stay in their place as you ride past. So do streams, the sea, church bells, passing cars, the riders next to you and the crowd at the start line.

![Central Park in autumn](screenshots/roads/central-park-autumn.jpg)

**New: Central Park, measured.** The full 9.8 km loop, with Cat Hill and Harlem Hill. The road, the hills and the trees come from a
laser survey and city maps, so the climbs and the distance match the real ones. Pick a season and drag the sun to any hour, snow included.

![9W in autumn](screenshots/roads/nine-w-autumn.jpg)

**Also new: 9W to Nyack.** The ride New York goes out for on Saturday: 65 km there and back, from the car park beside the George Washington
Bridge along 9W, through Piermont and Nyack to Nyack Beach, with 600 m of climbing, cars, group rides and the Hudson on your right. Laid out from two laser surveys and OpenStreetMap.

![Chattanooga Half on race morning](screenshots/roads/chattanooga-spring.jpg)

**[Watch how the Chattanooga course was made](trailer/chattanooga-phone.mp4)** (74 seconds, sound on).

**And a race course: Chattanooga Half.** The 91.5 km bike leg of the half-distance triathlon in May, arch to arch: along the river, out through St. Elmo, down the valley under
Lookout Mountain, up Andrews Lane and home through Chickamauga. Every bend, hill and painted line is measured. In spring it is race morning, with crowds, cones, aid stations and
two thousand simulated athletes. On other days it is an ordinary road with cars.

**[See every road and every screen](screenshots/README.md)**, starting with White Pass under the northern lights.

> **Early version.** Switchback has only been ridden with a simulated trainer so far. If you try it with real gear,
> please open an issue and say what worked. [What is and isn't tested](docs/STATUS.md)

## Download

**[Download Switchback for Mac](https://github.com/Vishvak365/switchback/releases/latest/download/Switchback-mac.zip)**.
You need an Apple silicon Mac (M1 or later) on macOS 14 or later.

1. Unzip it and drag Switchback to your Applications folder.
2. Open it. macOS will say it can't check the app, because it isn't notarized by Apple yet.
3. If you're happy to trust it, go to System Settings › Privacy & Security, scroll down and click **Open Anyway**.
   If you'd rather not, build it yourself from the code below.

From 0.1.1 on, Switchback updates itself. The version is at the bottom left of the window; when there is a newer one,
it says so there, and nothing is installed until you click. To look for updates it asks GitHub for the newest version
number and sends nothing about you. You can turn that off in Settings.

## Build it

You need an Apple silicon Mac on macOS 14 or later, and Xcode with its Metal toolchain
(`xcodebuild -downloadComponent MetalToolchain`). Intel Macs can't run it: the textures use a format
their graphics chips don't read.

    tools/build-app.sh          # makes build/Switchback.app

Or open `Switchback.xcodeproj` and press Run. For an iPhone or iPad, pick your own team under
Signing & Capabilities first.

## What it does

- **Sensors:** Bluetooth heart rate straps, power meters and pedals, speed and cadence sensors,
  FTMS trainers, Tacx trainers, Wahoo Direct Connect over Wi-Fi, Zwift controllers.
- **Holding watts (ERG):** if you stop, the load comes back in gently once you turn the pedals. It never asks for a
  burst of power first. One key switches between holding watts and feeling the road.
- **Workouts by watts or by heart rate.** With heart rate, the app moves the watts to keep you in the range.
- **Shifting without a controller:** arrow keys, on-screen buttons, or your phone. Scan a QR code and the phone
  becomes the shifter through its browser. Mechanical and electronic shifting on your own bike also works:
  the app works out your gear from wheel speed and cadence.
- **27 roads and 59 places to find** on one island, which draws itself as you ride. Every day also has a new road of its own.
  You can import GPX and FIT routes.
- **Riding with a friend:** same road, same workout, each at your own watts, and nobody gets dropped.
- **Reasons to come back:** a weekly duel with a friend or your own past, a rhythm you can mend, a journey over
  the Alps. All of it comes from real rides, and all of it works offline.
- **Sharing:** Strava upload as a virtual ride, FIT files for Garmin Connect, and a relief model of your road as a picture.

## Riding together from two homes

On the same Wi-Fi you need nothing. From two homes you need a small relay. `server/` runs on Cloudflare Workers
(`cd server && npx wrangler deploy`). Put its `wss://` address in Settings on both machines. Any computer both of you
can reach also works: `cd Kit && swift run switchback-relay`.

## More

[Architecture](docs/ARCHITECTURE.md) · [Status and what is untested](docs/STATUS.md) ·
[Group ride protocol](docs/protocol.md) · [Credits](docs/CREDITS.md) · MIT licence

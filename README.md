# Switchback

An open-source indoor cycling app for the Mac, with an iPad and iPhone version from the same code.
It drives your trainer, reads your sensors, and gives you roads worth riding. It works fully offline.
No account, no subscription.

[![Switchback trailer](docs/pictures/trailer.jpg)](trailer/Switchback-trailer-phone.mp4)

**[Watch the trailer](trailer/Switchback-trailer-phone.mp4)** (74 seconds, sound on). It was all filmed in the app and its own engine.
The watts and heart rate come from the built-in simulated rider.

| | |
| --- | --- |
| ![TV view with watts and heart rate next to the rider](docs/pictures/tv.jpg) | ![Riding by heart rate](docs/pictures/heart.jpg) |
| ![Finding a lighthouse](docs/pictures/lighthouse.jpg) | ![The garage](docs/pictures/garage.jpg) |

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

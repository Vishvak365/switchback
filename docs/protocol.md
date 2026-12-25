# Group ride protocol, version 1

A WebSocket to `/room/CODE`. Codes are six characters with no look-alikes (`RoomCode`).
The relay passes messages on, keeps the plan for late joiners, and never works out
anyone's position. Two relays speak it: `Kit/Sources/GroupRide` (inside the app, or
`swift run switchback-relay`) and `server/` (Cloudflare Workers).

Text frames are JSON with a kind in `t`. Unknown kinds are ignored.

| `t` | From | Carries |
| --- | --- | --- |
| `hello` | rider | `v`, `room`, `card` (name, kit, size, FTP) |
| `welcome` | relay | `peer` (your number), `peers`, `plan`, `now` |
| `join`, `leave` | relay | `peer`, `card` |
| `plan` | both | `plan`: road, workout, start time, group rules |
| `say` | both | `say`, up to 200 characters |
| `ping`, `pong` | rider, relay | `sent`, `now`: sets the shared clock |
| `refused` | relay | `why`, in words for the rider |

Binary frames are a rider's state, 17 bytes, little-endian, about five times a second. The
relay puts the sender's number (u16) in front.

| Offset | Type | Value |
| --- | --- | --- |
| 0 | u8 | 1 |
| 1 | u32 | relay clock, ms, wrapping |
| 5 | f32 | metres ridden |
| 9 | u16 | speed, cm/s |
| 11 | u16 | watts |
| 13 | u8 | heart rate, 0 if unknown |
| 14 | u8 | cadence |
| 15 | i8 | lane, 5 cm steps |
| 16 | u8 | bit 0: paused |

Limits: 50 riders a room, 40 messages a second each, 1 MB of text.

## Changing the backend

The app only knows `RideTransport`. Write another one and nothing else changes.

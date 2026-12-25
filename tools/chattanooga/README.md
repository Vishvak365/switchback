# How the Chattanooga course is made

The app reads what these scripts write: `Assets/worlds/chattanooga-K.world`, `Assets/textures/chattanooga_*_K.sbt` and `Kit/Sources/RideCore/ChattanoogaRoad.swift`.
They need Python with numpy, scipy, shapely and Pillow, the ARM encoder `astcenc`, and a data folder with OpenStreetMap extracts, laser points and aerial pictures (about 20 GB, not in this repository).

| Script | Makes |
| --- | --- |
| `laser.py` | the road as the laser saw it: how brightly the asphalt and its paint sent the light back. Works in the shade, where the pictures do not |
| `road.py` | the middle of the road, its height, how much it leans in the bends, its width, lanes, every painted line, how pale and cracked the surface is |
| `water.py`, `ground.py` | rivers and ponds; heights, cover, field colours and each tree, in eighteen windows |
| `poles.py`, `town.py` | the pole line; houses, bridges, wires, street furniture |
| `ride.py` | the line that the rider follows, and where the stretches change |
| `race.py` | race morning: arch, barriers, cones, aid stations, police, crowds. Called by `world.py` |
| `graves.py` | the headstones of the cemeteries beside the course, found one by one in the pictures. After `ride.py`, before `town.py` |
| `world.py` | packs a window for the app: `world.py DATA ASTCENC REPO [K ...]` |

The signs, barriers, bikes and the rest are modelled by `tools/blender/race_props.py`, the people's gestures by `tools/blender/park_people.py`.
Run them in the order above. Four windows at a time take about eight minutes on an M-series Mac.

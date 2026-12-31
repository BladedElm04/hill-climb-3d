# Hill Climb 3D

An original 3D off-road hill-climbing game prototype made with Godot 4.

## Current gameplay systems
- Runtime procedural terrain generation. New hill segments are generated ahead of the vehicle and old segments are removed behind it.
- Difficulty ramps up with distance by increasing terrain slope variation.
- Physics-driven vehicle with four raycast suspension points and airborne pitch control.
- Rollover detection: remaining upside down triggers a run-ending crash.
- Distance, speed and fuel HUD. Fuel drains over time; green fuel cans restore it.
- Collectible coins and distance checkpoints with bonus rewards.
- Main menu, run-over screen and garage with engine, suspension, tire and fuel-tank upgrades.
- Coins, best distance and upgrade levels are saved locally using Godot ConfigFile.
- Keyboard and Android touch controls.

## Controls
- W / Up: accelerate
- S / Down: brake / reverse
- In the air, W / Up and S / Down control vehicle pitch (nose up / nose down)
- Android: on-screen gas and brake buttons

## Requirements and run
- Godot Engine 4.3 or newer.
- Compatibility renderer is selected for broad PC and Android support.
- Procedural ground uses continuous world-scale UVs, a blended dirt/grass trail, and a generated tangent-space detail normal map.
- Import this repository in Godot Project Manager and open `project.godot`.
- Press F6 or F5 to run.

## Notes
This is an evolving prototype. Physics values, procedural generation and mobile layout still need in-engine testing and tuning. It is not affiliated with or a copy of Hill Climb Racing.

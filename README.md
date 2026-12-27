# Bloxro

A VR game where legless players chase each other around a map, using their arms
to run, climb and fight. This is the movement prototype, made in Godot 4.4+.
There is no multiplayer or combat yet.

## Try it

1. Import this folder in Godot and press F5.
2. For VR, start your headset's PC link (Quest Link, SteamVR) before pressing F5.
   Without a headset, the game starts with desktop controls.

| Action | In VR | On desktop |
| --- | --- | --- |
| Run | Slap the ground behind you | Hold W |
| Jump | Push down hard with both hands | Space |
| Reach | Move your hand | Left / right mouse button |
| Climb | Hold grip on an orange wall, pull down | Hold Shift, reach, let go of the mouse |
| Fling | Let go of the grip while pulling | Let go of Shift while pulling |
| Turn | Right thumbstick | Mouse |
| Restart | - | R |

The hands glow green to red as the grip meter runs out. Blue walls are slick and
can't be grabbed. Running straight on a Quest also needs Godot's Android export
setup and the OpenXR Vendors plugin, which aren't included yet.

## Tuning

Select the root of `scenes/player.tscn` to change speeds, reach and grip time in
the Inspector. The movement code is in `scripts/arm_player.gd`.

## Tests

    godot --headless --path . --import
    godot --headless --path . res://tests/test_movement.tscn

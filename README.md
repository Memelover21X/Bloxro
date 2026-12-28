# Bloxro

A VR game where legless players chase each other around a map, using their arms
to run, climb and fight. This is the movement prototype, made in Godot 4.4+.
There is no
multiplayer yet, but friendly bots play alongside you while a brute hunts you all.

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
| Restart | B button | R |

The hands glow green to red as the grip meter runs out. Blue walls are slick and
can't be grabbed.

## Run it on a Quest over USB

The "Meta Quest" export preset is included. It covers Quest 2, 3 and Pro.

Set up once:

1. **Headset:** turn on developer mode for it in the Meta Horizon phone app. On
   Windows, also install Meta's ADB driver.
2. **Computer:** install OpenJDK 17 and Android Studio, and open Android Studio
   once so that it installs the Android SDK.
3. **Godot:** in Editor Settings > Export > Android, set the Java SDK path and
   the Android SDK path (the folder that contains `platform-tools`).
4. **Export templates:** Editor > Manage Export Templates > Download and Install.
5. **Quest plugin:** search for "OpenXR vendors" in Godot's asset library tab.
   Install the version that matches your Godot, then restart the editor.
6. **Build template:** Project > Install Android Build Template.

Then, each time:

1. Plug in the headset, put it on and accept "Allow USB debugging".
2. Click the remote deploy button near the play button at the top right of
   Godot, and pick your Quest. The game installs and starts by itself.

The first build is slow. If the headset isn't offered, run `adb devices`: it
should be listed as `device`, not `unauthorized`. If the game opens as a flat
window, check that step 5 is done and that Project > Export > Meta Quest shows
XR Mode as OpenXR and the Meta plugin as enabled.

More detail: [Deploying to Android](https://docs.godotengine.org/en/stable/tutorials/xr/deploying_to_android.html)
and [Exporting for Android](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html).

## The brute

It sleeps for 20 seconds, then prowls the map listening for you and the friendly
bots. Loud slaps, running and talking draw it in. It sees poorly, so moving gently,
staying quiet and keeping out from in front of it all work. If it loses you, it
searches nearby and then goes back to prowling.

It is faster than you, but it roars first, tires after 6 seconds, climbs slowly and
can't fit through tunnels, crawl holes or the wall-jump corridor. If it grabs you,
shake your hands to break free.

The game asks to use the microphone so that the brute can hear you. It only checks
how loud you are, and never records or sends anything. On the root of
`scenes/main.tscn` you can turn off `Brute Hears Voice` or `Brute Enabled`. The
brute's senses and timings are at the top of `scripts/brute_bot.gd`.

## Tuning

Select the root of `scenes/player.tscn` to change speeds, `Arm Scale` and grip time in
the Inspector. The movement code is in `scripts/arm_player.gd`.

## Versions

Each version sent out for testing gets the next number, shown in Godot's project
list and in the game. Set it with `tools/set_version.sh <number>`.

## Tests

    godot --headless --path . --import
    godot --headless --path . res://tests/test_movement.tscn
    godot --headless --path . res://tests/test_bots.tscn

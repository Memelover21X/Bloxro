# Bloxro

A VR game where legless players chase each other around a map, using their arms
to run, climb and fight. This is a prototype, made in Godot 4.8.
You fight other players, or bots, while a brute hunts you all.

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
| Punch | Swing with grip held | - |
| Shove | Swing with an open hand | - |
| Grab someone | Touch them, then squeeze grip | - |
| Pick up a bottle or can | Touch it, then hold grip | Reach for it, then hold Shift |
| Throw | Swing and let go of grip | Let go of Shift while reaching |
| Headlamp | A button | F |
| Turn | Right thumbstick | Mouse |
| End the vote, restart, or next round when dead | B button | R |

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

## The base and the lobby

The game opens in the base, a big room with a statue for each game. In front of each one:

- **Play** looks online for others who want the same game. If there is nobody, you
  start a room that others can join, and bots fill in.
- **Play alone** stays offline, with bots.

The base is shared: up to 8 players who are there at the same time see each other, with
their colour above their heads. Bots leave as real players arrive. Only positions and
colours are sent, and nobody can be hurt there. See `scripts/shared_base.gd`.

Both lead to that game's lobby. Poke a board there to vote for a map before the 20
seconds run out; B ends the vote early. There are four to choose from, listed in
`scripts/map_styles.gd`. The Factory, Blackout and Meltdown share one layout, with different
lighting. The Backrooms is a maze of its own. When a match ends, everyone
goes back to the lobby. **Back to base** leaves it.

## The Backrooms

A maze of 36 yellow rooms with a low ceiling, in `scripts/backrooms.gd`. Its walls are
written as letters in `ACROSS` and `DOWN`, so the maze can be changed there.

- Five rooms are closets. The only ways in are crawl holes and narrow gaps, which the
  brute can't fit through. Each has two exits.
- The lights blink and then fail twice a round, at 16 and 38 seconds, for everyone at once.
- The orange pillars can be climbed, but nobody can stand on top of anything.

## Game modes

The statue you pick chooses the mode. The outer two boards in the lobby can change it,
if more people vote for the other one. The bots don't vote on this.

- **Last one alive** is the usual two rounds, described below.
- **Be the brute** gives players turns as the brute, hunting everyone else for
  1 minute. The others get 8 seconds to hide first. A match has two turns, and goes to
  whoever has had fewest. A player alone takes turns with the computer's brute.

The brute is twice the size, 20% faster and has longer arms, but it can't fit through
small gaps. It can punch, and grab with either hand. To tear someone apart, grab them
with one hand, grab them with the other too, and pull. Shaking still breaks free, and
enough punches stun it. Each catch scores 1, catching everyone scores 3 more, and
surviving scores 2. The rules are in `scripts/hunt.gd`.

## Playing online

Poke **Play** by a statue to join anyone who is looking for that game. To play with
friends, use the **room** page of the computer in the base. Up to 8 can play, and bots fill in when there are fewer than 4 of you.
Everyone needs the same version of the game.

The first player in a room is its host, and their headset runs the match. If they
leave, the room closes. Anyone who joins during a round watches until the next one.
There is no voice chat yet.

Online play needs a relay, which has to be set up once. See `server/README.md`.

## Rounds

A match is two rounds of 1 minute each. The last one alive wins 3 points, and each kill is worth 1.

- Everyone can take three hits. A punch counts as one, or two if it hits the head or
  you are diving. Each one opens bloody wounds in the flesh, on your own arms too, and
  they close after 8 seconds without damage.
- Falling more than about 7 m hurts, and 12 m hurts twice as much. Being thrown into
  the floor or a wall also breaks one.
- A shove doesn't hurt, but it knocks people back. If the brute then gets them,
  the kill is yours.
- A grab lasts 1.5 seconds at most, then takes 4 seconds to recharge.
- Two quick punches to the brute's face stun it. Nothing kills it.
- The bots are friendly until you hit them. After 25 seconds comes the
  showdown: healing stops and they fight everyone. After 45 seconds, survivors get hurt
  at random until one is left.
- Dead players become ghosts who can move around and watch.

## Throwing things

Bottles and cans lie around the map, and glow faintly. Throw one hard and the brute
goes to look at the noise, unless it can tell where its target is. Bottles smash, and
come back after 15 seconds. Cans can be used again. Hitting someone knocks them back
without hurting them, and hitting the brute makes it come for you.

## The computer

There is a computer on the left wall of the base, and another in the lobby. Poke the menu
on its left to change pages.

- **room**: shows the room you are in, and how many players are there. To meet friends, all
  type the same 5 letters or numbers on the keyboard beside it, and press **enter**.
- **color**: pick a colour for your fur or face, make it lighter or darker, or get a
  random one. The monkey beside the one in the base shows how you look, and other players see it
  too. Colours are stored as hexadecimal, but nobody has to type any.
- **settings**: turning, arm length, brightness, whether the brute can hear your voice,
  and how much the edges of the view darken when you move fast. They are listed in
  `scripts/game_settings.gd`.

Everything is saved for next time. The typeface is Outfit, under the Open Font License in
`scenes/computer_font_license.txt`.

## The models

Players and bots use `scenes/ape.glb`, and the brute uses `scenes/brute.glb`. Both are
sculpted from two reference drawings by `art/apes/build.py`, which has their shapes and
faces as numbers. To change them, edit it and run it again. The first model, made in
Blender, is still in `art/monkey`.

The trigger bends the first finger, the grip bends the second, and touching the buttons or
stick tucks in the thumb. Fingers stay straight while a hand is on something.

`scripts/monkey_model.gd` moves the bones and adds the black outline, and
`scripts/arm_bend.gd` decides where the elbows go. Players see their own arms and hands,
but not the rest of their body.

## The brute

It sleeps for 8 seconds, then prowls the map listening for you and the friendly
bots. Loud slaps, running and talking draw it in. It sees poorly, so moving gently,
staying quiet and keeping out from in front of it all work. If it loses you, it
searches nearby and then goes back to prowling.

It is faster than you, but it roars first, tires after 6 seconds, climbs slowly and
can't fit through tunnels, crawl holes or the wall-jump corridor. If it grabs you,
shake your hands to break free.

The game asks to use the microphone so that the brute can hear you. It only checks
how loud you are, and never records or sends anything. Set **My voice** to
**Ignored** on the computer to turn it off. To practise without the brute, turn off
`Brute Enabled` on the root of `scenes/main.tscn`. The brute's senses and timings are at the top of `scripts/brute_bot.gd`.

## Tuning

Gravity is `GRAVITY` in `scripts/level.gd`. Select the root of `scenes/player.tscn` to change speeds, noise and grip time in
the Inspector. The movement code is in `scripts/arm_player.gd`.

## Updates

The panel on the left wall of the base says when there is a newer version. Poke
**Update** twice to get it. The game then closes, and pressing Play in Godot starts the
new version. This works on a PC and in the Quest's Godot app, but not in an exported app.

It replaces the game's own files, so changes you have made to them are lost. Files you
have added yourself are left alone. `files.txt` lists what belongs to the game, and is
written by `tools/set_version.sh`.

## Versions

Each version sent out for testing gets the next number, shown in Godot's project
list and in the game. Set it with `tools/set_version.sh <number>`.

## Tests

    godot --headless --path . --import
    godot --headless --path . res://tests/test_movement.tscn
    godot --headless --path . res://tests/test_bots.tscn
    godot --headless --path . res://tests/test_fighting.tscn
    godot --headless --path . res://tests/test_scrap.tscn
    godot --headless --path . res://tests/test_hunt.tscn
    godot --headless --path . res://tests/test_hub.tscn
    godot --headless --path . res://tests/test_looks.tscn
    godot --headless --path . res://tests/test_backrooms.tscn

.

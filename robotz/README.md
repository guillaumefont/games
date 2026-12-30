# Robotz

Build a robot from the ground up by dragging its parts into place (bottom, body, arms, head, weapons), then drive it in a 3D arena against the
computer's robots. For phones, landscape, in Godot 4.7. The game's text is in French.

Play: https://guillaumefont.github.io/games/robotz/ (Android APK: `robotz.apk` there; it updates itself).

Twelve weapons and twelve teams. Everything is built with materials: a few to start with, then what fights bring (half the
materials of the beaten leader). Beating a new team also unlocks its leader's weapon. Parts are never lost, and a spare one
can be turned back into its materials.

## Controls

- **Left thumb**: joystick, the robot moves all the time.
- **Right thumb**: joystick to aim. Every weapon fires that way as long as it is held. There is no button.
- Workshop: build a part, then drag it onto the robot. Drag it off to put it back in stock, drag beside the robot to turn it.
- Keys: WASD / ZQSD to move, arrows to aim and fire.

## Rules

- Five robots against five, in a wide arena with pillars for cover. No time limit: a team loses when its five robots are
  destroyed. The computer plays the other nine.
- One life for each robot, shown over it. No part breaks before the end.
- Shots go through team mates. A light aim assist corrects a shot that is a few degrees off. No luck anywhere.
- Small body: two small arms, 2 weapons on the torso; 6 insect legs or 4 wheels. Medium body: two medium arms, 3 weapons; any
  bottom. Big body: two big arms, 4 weapons; 4 wheels or 2 mechanical legs. One more weapon goes on the head.
- Small arms hold 1 close weapon (saw or hammer), medium ones 1 of any kind, big ones 2. There are no fists: the saw and the hammer are the close weapons.
- Decorations (shoulder plates, wings, horns, spikes) are only for looks.
- Any weapon fits any place, and reaches every height from there. The weight is the limit: an overloaded robot is slow.
- Weapons share the robot's power: each one beyond two slows them all down a little.

See `AGENTS.md` for how the code is laid out.

# Robotz

Build a robot from the ground up by dragging its parts into place (bottom, body, arms, head, weapons), then drive it in a 3D arena against the
computer's robots. For phones, landscape, in Godot 4.7. The game's text is in French.

Play: https://guillaumefont.github.io/games/robotz/ (Android APK: `robotz.apk` there; it updates itself).

Twelve weapons and twelve teams. Everything is built with materials: a few to start with, then what fights bring (half the
materials of the beaten leader). Beating a new team also unlocks its leader's weapon. Parts are never lost, and a spare one
can be turned back into its materials.

## Controls

- **Left thumb**: joystick, the robot moves all the time.
- **Right thumb**: joystick to aim. The robot and the view turn towards where it points, and every weapon fires as long as it is
  held. Pushed straight up, it fires ahead. 
- **Round button**: the movement module on the robot's back, for a few seconds, then it recharges. Key: space.
- Both follow the view, which is behind the robot: up is always straight ahead.
- Workshop: build a part, then drag it onto the robot. Drag it off to put it back in stock, drag beside the robot to turn it.
- Keys: WASD / ZQSD to move, arrows to aim and fire.

## Rules

- Five robots against five, on a platform in the sky with containers for cover. No time limit: a team loses when its five robots are
  destroyed. The computer plays the other nine.
- One life for each robot, at the bottom of the screen for yours. No part breaks before the end.
- Shots go through team mates. A light aim assist corrects a shot that is a few degrees off. No luck anywhere.
- Four weapons on every robot: two on the shoulders, two a little below. Arms carry none, they make the weapons hit harder: 3, 6
  or 10 % for each small, medium or big arm.
- Two modes: destroy the other team, or hold the zones A, B and C. There, destroyed robots come back after 6 s and the first
  team with 150 points wins.
- One movement module on the back, out of twelve: big jump, side thrusters, rush, turbo, hover cushion, grappling hook, jetpack, glider
  wings, magnetic soles, teleporter, return beacon, springboard. They move the robot and never touch an opponent. Some lead to
  the top of the containers.
- Small body: small arms; 6 insect legs or 4 wheels. Medium body: up to medium arms; any bottom. Big body: up to big arms;
  4 wheels or 2 mechanical legs.
- Decorations (shoulder plates, wings, horns, spikes) are only for looks.
- Any weapon fits any place, and reaches every height from there. The weight is the limit: an overloaded robot is slow.
- Weapons share the robot's power: each one beyond two slows them all down a little.

See `AGENTS.md` for how the code is laid out.

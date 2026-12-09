# Zinc

A 3D café pinball table for phones (portrait), in Godot 4.7. Inspired by the tables that stood
by the bar in French cafés: a red and cream awning, espresso-cup pop bumpers, two ramps that cross
(the bar-counter ramp and a steel wireform up the middle), an upper flipper, a cash-register saucer,
croissant drop targets, chime bells and a dot-matrix score display. The ramps are real slopes:
a weak shot rolls back down.

Play: https://guillaumefont.github.io/games/zinc/ (Android APK: `zinc.apk` there).

## Controls

- Touch the **left / right half** of the screen: left / right flipper (the right half also works
  the upper flipper).
- While the ball waits in the shooter lane, **hold the right half** to pull the plunger, let go to shoot.
  A soft pull drops the ball into the top lanes (skill shot on the blinking lane; the flippers move it).
- **Slide a finger up** quickly to nudge. Too often and the table tilts.
- Keys: Left / Z / left Shift, Right / M / right Shift, Space or Down for the plunger, Up to nudge, Esc to pause.

## Rules

- **C-A-F-E** top lanes raise the end-of-ball bonus multiplier (up to 5x).
- **Croissants** (drop targets): a full bank lights the lock at **la caisse** (the till). Three locks start
  **Happy Hour**, a three-ball multiball where both ramps score jackpots.
- **Le comptoir** (left ramp) and **le zinc** (the centre wireform, worth double) build combos.
- Otherwise the till serves **orders**, 30 seconds each: an espresso (15 pop bumpers), a croissant
  (6 drop targets), a café crème (3 ramps), the bill (40 spins of the ticket spinner). Two orders light the
  extra ball, all four score *service compris*.
- **La carte** (the three stand-up targets) relights the left outlane kickback.
- Ball save for 10 s after each launch. A match number at the end, like the old tables.

See `AGENTS.md` for how the code is laid out.

# Poudreuse

*Working title.* A 3D ski game for phones (portrait), in Godot 4.7. Ski down a mountain in
third person, steering with one finger, and open the ski domain piste by piste: each piste
has a challenge, and meeting it lifts the clouds off the next ones.

Play: https://guillaumefont.github.io/games/poudreuse/ (Android APK: `poudreuse.apk` there).

## Controls

- **One finger, progressive**: rest it in the middle of the screen to ski straight, move it
  to the side to turn; the further out, the sharper the turn. Let go and the skis drift back
  to the fall line (straight down the slope). A gauge at the bottom shows the turn.
- Carving scrubs speed; trees knock you over.
- Keys: Left / A, Right / D, Esc to pause.

## The domain

Six pistes on one steep, toy-like mountain, coloured like French piste maps. Every piste starts at a
**start gate** on the summit: ski between its two posts to take its challenge. Closed pistes
have a grey gate with a rope and are hidden under clouds; only Les Marmottes is open at first.
At the village, **the lift** (téléski) takes you back up to the summit. The map (home screen,
and from the pause card) shows the domain; SKI THERE drops you above a piste's start gate.

Every piste is a race. Gates set the line; what a missed gate costs depends on the race.

| # | Piste | Level | Race | Rule | Features | Opens |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Les Marmottes | Green | Giant slalom, 30 gates | Pass 80% of the gates | 3 jumps | Le Chamois, L'Edelweiss |
| 2 | Le Chamois | Blue | Slalom, 53 gates | Pass 85% of the gates | | L'Aigle |
| 3 | L'Edelweiss | Blue | Super-G, 19 gates | Under 1:22, +3 s per miss | 3 jumps | Le Bouquetin |
| 4 | L'Aigle | Red | Slalom, 53 gates | Under 1:44, +3 s per miss | moguls | Le Mur |
| 5 | Le Bouquetin | Red | Descent, no gates | Under 1:14 | 4 jumps, moguls | Le Mur |
| 6 | Le Mur | Black | Giant slalom, 34 gates | No miss at all | 2 mogul fields | |

See `AGENTS.md` for how the code is laid out.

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

Six pistes on one toy-like mountain, coloured like French piste maps. Every piste starts at a
**start gate** on the summit: ski between its two posts to take its challenge. Closed pistes
have a grey gate with a rope and are hidden under clouds; only Les Marmottes is open at first.
At the village, **the lift** (téléski) takes you back up to the summit. The map (home screen,
and from the pause card) shows the domain; SKI THERE drops you above a piste's start gate.

| # | Piste | Level | Challenge | Opens |
| --- | --- | --- | --- | --- |
| 1 | Les Marmottes | Green | Slalom: 8 of 10 gates | Le Chamois, L'Edelweiss |
| 2 | Le Chamois | Blue | 9 of 12 snowflakes | L'Aigle |
| 3 | L'Edelweiss | Blue | Village in under 1:24 | Le Bouquetin |
| 4 | L'Aigle | Red | Slalom: 11 of 14 gates (narrow) | Le Mur |
| 5 | Le Bouquetin | Red | 11 of 14 snowflakes | Le Mur |
| 6 | Le Mur | Black | Village in under 1:19 | |

See `AGENTS.md` for how the code is laid out.

# Poudreuse

*Working title.* A 3D ski game for phones (portrait), in Godot 4.7. Ski down a mountain in
third person, steering with one finger, and open the ski domain piste by piste: each piste
has a challenge, and meeting it lifts the clouds off the next ones.

Play: https://guillaumefont.github.io/games/poudreuse/ (Android APK: `poudreuse.apk` there).

## Controls

- **Hold the left half** of the screen to carve left, **the right half** to carve right.
  Let go and the skis drift back to the fall line (straight down the slope).
- Carving scrubs speed; trees knock you over.
- Keys: Left / A, Right / D, Esc to pause.

## The domain

Six pistes on one mountain, coloured like French piste maps. Only Les Marmottes is open at first.

| # | Piste | Level | Challenge | Opens |
| --- | --- | --- | --- | --- |
| 1 | Les Marmottes | Green | Slalom: 8 of 10 gates | Le Chamois, L'Edelweiss |
| 2 | Le Chamois | Blue | 9 of 12 snowflakes | L'Aigle |
| 3 | L'Edelweiss | Blue | Village in under 1:24 | Le Bouquetin |
| 4 | L'Aigle | Red | Slalom: 11 of 14 gates (narrow) | Le Mur |
| 5 | Le Bouquetin | Red | 11 of 14 snowflakes | Le Mur |
| 6 | Le Mur | Black | The steep half in under 0:52 | |

See `AGENTS.md` for how the code is laid out.

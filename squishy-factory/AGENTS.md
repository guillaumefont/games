# Notes for coding agents

Started 2026-12-28 from Guillaume's voice requests. Web prototype first, like Skid Circuit; a Godot port may follow.

- **Slime is the base of everything** (Guillaume, 2026-12-28): it is sold alone or kept in the reserve as the filling
  of more complex squishies.
- **Orders combine options, richer with the level** ("les commandes peuvent être très riches, ça dépend du niveau du
  rush"). He rejected fixed recipes. `RUSHES[n].max` caps the options of an order, `rich` is how often each is used.
- **Finishing a rush unlocks options** ("X commandes à faire dans un temps donné"); **the inventory lists options, never
  combinations** ("il y en a trop"). Casual mode has no time limit and only what was unlocked.
- **A mini squishy is a shape**, not something hidden inside another squishy.
- **The wax crust** cracks the first time the squishy is squeezed.
- Planned order of the next chapters: gel and water balls, slow foam (butter), mochis and tabas, masterpieces.

Code, in `web/`:

- `rules.js`: options, rushes, orders, matching, scores. No drawing; `tests/rules_test.mjs` runs it in Node.
- `soft.js`: shapes (one function per shape, a surface point for each direction), `Soft` (up to four finger dents that
  rise back slowly, done in the vertex shader), `Squishy`, `Dough` (rolled, then gathered pleat by pleat), the wax shards.
- `main.js`: the workshop (bowl, board, pedestal), screens, fingers, loop. `audio.js`: all sounds are synthesised.
- `haptics.js`: vibration patterns that imitate a squishy (Guillaume, 2026-12-28), on the home screen's squishy only until
  he has felt them on his Android phone. iOS browsers cannot vibrate.
- To try a level: `__squishy.save = { rush: 9 }` in the console. `window.__still = true` before loading stops the
  loop, and `__squishy.tick(dt)` steps it, for screenshots.
- Order times in `RUSHES` are a first guess: tune them after Guillaume has played.

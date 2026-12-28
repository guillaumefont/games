# Squishy Factory

A squishy-making game: make slime, sell it in a pot or use it to fill dumplings, mould foam squishies, and squeeze everything. French text.

Customers come into the shop, leaf through the catalogue and order. There are two production lines,
one on each side of the start: slime (slime, colours, mixing, glitter, dumplings, charms, wax) and foam (moulding, painting, charms, wax).
The belt carries the squishy by itself from one station to the next, where the finger pours, mixes, draws, pleats or decorates. Each order has its own tray: while the mixer or the oven
works on one, a tap on another card puts that one on the belt.

- **Rushs**: a number of orders to make in a given time. Finishing one unlocks an option, or opens a station (a texture, a shape, an
  add-in, a finish), and customers then combine it with everything already unlocked: orders start very simple and
  get richer.
- **Mode casual**: no clock, no orders, with every option open. Squishies can be kept on a shelf.
- **Inventaire**: the options won so far, and silhouettes of the others.

Godot 4.7, for Android and the web, with chapters 1 (slime), 2 (moulding) and 3 (dumplings): 15 rushes. In casual mode every option is
open from the start.

    godot --path .                                      # play
    godot --headless --path . --import                  # once, before the tests
    godot --headless --path . --script tests/rules_test.gd
    godot --headless --path . --script tests/play_test.gd
    godot --headless --path . --script tests/update_test.gd

`web/` is the first prototype (Three.js, no build step), published under `prototype/`; `node tests/rules_test.mjs` checks
its rules. Three.js 0.188 is in `web/lib` (MIT). The Fredoka font is under the OFL.

# Squishy Factory

A squishy-making game: make slime, sell it in a pot or use it to fill dumplings, and squeeze everything. French text.

- **Rushs**: a number of orders to make in a given time. Finishing one unlocks an option (a texture, a shape, an
  add-in, a finish), and customers then combine it with everything already unlocked: orders start very simple and
  get richer.
- **Mode casual**: no clock, no customers, with the options won in the rushes. Squishies can be kept on a shelf.
- **Inventaire**: the options won so far, and silhouettes of the others.

This first version is a web prototype (`web/`, no build step) with chapters 1 (slime) and 2 (dumplings): 10 rushes.

    cd squishy-factory/web && python3 -m http.server   # then open http://localhost:8000
    node squishy-factory/tests/rules_test.mjs

Three.js 0.188 is in `web/lib` (minified with esbuild, MIT). The Fredoka font is under the OFL.

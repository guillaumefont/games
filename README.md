# games

Monorepo for Guillaume's games. The first three games were imported from their original repositories with their full `main` history.

| Folder | Original repository |
| --- | --- |
| [`tether-rally/`](tether-rally/) | [guillaumefont/tether-rally](https://github.com/guillaumefont/tether-rally) |
| [`star-breaker/`](star-breaker/) | [guillaumefont/star-breaker](https://github.com/guillaumefont/star-breaker) |
| [`aurite-front/`](aurite-front/) | [guillaumefont/aurite-front](https://github.com/guillaumefont/aurite-front) |
| [`perigee/`](perigee/) | None: started here (2026-11-16) |
| [`mer-des-brumes/`](mer-des-brumes/) | None: started here (2026-11-18) |
| [`vantage/`](vantage/) | None: started here (2026-11-23) |
| [`grand-prix-de-gym/`](grand-prix-de-gym/) | None: started here (2026-11-28), from a web prototype made with Constance |
| [`skid-circuit/`](skid-circuit/) | None: started here (2026-12-04), top-down racing prototype (web only) |
| [`quiet-hands/`](quiet-hands/) | None: started here (2026-12-05) |
| [`zinc/`](zinc/) | None: started here (2026-12-08) |
| [`poudreuse/`](poudreuse/) | None: started here (2026-12-20), 3D ski prototype |

Use `git log -- <folder>` to see a game's history.

## Play

All the games are published on one GitHub Pages site: https://guillaumefont.github.io/games/

| Game | Main build | Pull request N |
| --- | --- | --- |
| Tether Rally | [`/games/tether-rally/`](https://guillaumefont.github.io/games/tether-rally/) | `/games/tether-rally/pr/N/` |
| Star Breaker | [`/games/star-breaker/`](https://guillaumefont.github.io/games/star-breaker/) | `/games/star-breaker/pr/N/` |
| Aurite Front | [`/games/aurite-front/`](https://guillaumefont.github.io/games/aurite-front/) | `/games/aurite-front/pr/N/` |
| Perigee | [`/games/perigee/`](https://guillaumefont.github.io/games/perigee/) | `/games/perigee/pr/N/` |
| Mer des Brumes | [`/games/mer-des-brumes/`](https://guillaumefont.github.io/games/mer-des-brumes/) | `/games/mer-des-brumes/pr/N/` |
| Vantage | [`/games/vantage/`](https://guillaumefont.github.io/games/vantage/) | `/games/vantage/pr/N/` |
| Grand Prix de Gym | [`/games/grand-prix-de-gym/`](https://guillaumefont.github.io/games/grand-prix-de-gym/) | `/games/grand-prix-de-gym/pr/N/` |
| Skid Circuit | [`/games/skid-circuit/`](https://guillaumefont.github.io/games/skid-circuit/) | `/games/skid-circuit/pr/N/` |
| Quiet Hands | [`/games/quiet-hands/`](https://guillaumefont.github.io/games/quiet-hands/) | `/games/quiet-hands/pr/N/` |
| Zinc | [`/games/zinc/`](https://guillaumefont.github.io/games/zinc/) | `/games/zinc/pr/N/` |
| Poudreuse | [`/games/poudreuse/`](https://guillaumefont.github.io/games/poudreuse/) | `/games/poudreuse/pr/N/` |

## CI

Each game has its own workflows in `.github/workflows/`, named after its folder, and they only run when a
change touches that game's folder (or its workflows):

- `<game>-build.yml` exports Web and/or Android, publishes the build to its folder on the `gh-pages` branch,
  and comments a preview link on pull requests (removed when the PR closes).
- `tether-rally-sim.yml`, `star-breaker-test.yml`, `aurite-front-sim.yml`, `perigee-test.yml`, `mer-des-brumes-test.yml`, `vantage-test.yml`, `grand-prix-de-gym-test.yml`, `skid-circuit-test.yml`, `quiet-hands-test.yml`, `zinc-test.yml`, `poudreuse-test.yml` run the headless tests.
  Perigee is a Godot game too since 2026-11-16; its builds also publish the original web prototype under `prototype/`.
  Mer des Brumes (pirate naval battles, 2026-11-18) does the same with its web prototype.
  Vantage (vertical shmup with third-person chase episodes, 2026-11-23) and Grand Prix de Gym update themselves on Android like the others.
  Skid Circuit (top-down racer, 2026-12-04) is a web prototype with no build step: its build workflow only publishes `skid-circuit/web/`.
  Quiet Hands (squad stealth tactics in real time, 2026-12-05; working title) updates itself on Android too.
  Zinc (3D café pinball, portrait, 2026-12-08) updates itself on Android too.
  Poudreuse (3D ski, third person, portrait, 2026-12-20; working title) updates itself on Android too.
- `ci-gate.yml` (check **CI gate**) waits for the workflows a PR triggers and passes only if all of them pass.
  It is the one required check on `main`.
- `pages.yml` deploys the whole `gh-pages` branch, plus the site's root pages from `.github/pages/`
  (the list of games and the shared 404 page). It needs Settings > Pages > Source = "GitHub Actions".

Build numbers start at 1001, so APKs from here install over the ones built in the old repositories.

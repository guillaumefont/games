# Carre's race server

Passes the riders' places between the phones of a race: a Cloudflare Worker with one Durable Object that
keeps the rooms in memory. Nothing is stored; there are no names and no accounts. It fits Cloudflare's free plan.

## Put it online (once)

1. In Cloudflare, make an API token from the "Edit Cloudflare Workers" template, and copy the account id.
2. In the GitHub repository, Settings > Secrets and variables > Actions, add `CLOUDFLARE_API_TOKEN` and
   `CLOUDFLARE_ACCOUNT_ID`. The "Carre race server" workflow then deploys on each change here, and prints
   the address (`https://carre-race.<account>.workers.dev`).
3. Set `URL` in `scripts/net.gd` to that address with `wss://` in front, no trailing slash.

Or by hand: `npx wrangler login && npx wrangler deploy` in this folder.

## Try it

`node test.mjs` runs the rooms with pretend phones. `npx wrangler dev`, then start the game with
`CARRE_SERVER=ws://localhost:8787`, twice, for a real race.

The messages are listed at the top of `src/lobby.js`.

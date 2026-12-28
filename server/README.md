# Bloxro relay

A small Cloudflare Worker that passes messages between headsets, so that players
can share a room. The game itself runs on the host player's headset.

## Put it online

It works on Cloudflare's free plan, and can be set up from a phone's browser.

1. Sign up at [dash.cloudflare.com](https://dash.cloudflare.com).
2. Go to **Workers & Pages**, create a Worker from a Git repository, and choose
   this repository. Cloudflare asks to connect to GitHub the first time.
3. Use these settings, and leave the build command empty:
   - Project name: `bloxro-relay`
   - Root directory: `server`
   - Production branch: the branch that has this folder
   - Deploy command: `npx wrangler deploy`
4. When it has deployed, open its `workers.dev` address. It should say
   "The Bloxro relay is running."
5. Put that address in `scripts/net_config.gd`, starting with `wss://` instead of
   `https://`.

From a computer, `npm install` and `npx wrangler deploy` in this folder do the same.

## Free plan limits

Cloudflare's free plan allows 100,000 requests a day, and counts 20 messages as
one. A headset sends 15 messages a second, so four players use about 11,000
requests an hour: roughly 9 hours of play a day. After that, online play stops
until midnight UTC.

## Tests

    npm install
    npm run dev     # leave this running
    npm test        # in a second terminal

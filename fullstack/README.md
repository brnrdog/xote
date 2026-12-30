# Support desk: a fullstack proof of concept for Xote

A page is a question that the server keeps answering for as long as it is open. The design, and why it is this one, is in [`docs/proposals/fullstack.md`](../docs/proposals/fullstack.md).

Needs Node 22.13 or later.

```bash
npm install
```

```bash
npm start
```

It prints its address and the demo accounts (password `demo`). Data is kept in `data/desk.sqlite`, filled with a few tickets when it is empty; delete the directory to start again. `PORT`, `HOST`, `DATABASE` and `SECURE_COOKIES=1` change the obvious things.

```bash
npm test
```

`npm run test:domain` runs only what needs no server, DOM or database. The browser tests need `playwright` with Chromium, and say so loudly when they are skipped.

| Where | What |
| --- | --- |
| `contexts/<name>/shared` | Rules, queries, commands and screens of a context. Runs on both sides. |
| `contexts/<name>/server` | Its storage and its answers. |
| `app/ui`, `app/server` | The two `main`s. `Wiring.res` connects the contexts. |
| `kit/` | The reusable parts. They know nothing about support desks. |
| `scripts/check-boundaries.mjs` | What may refer to what, and what may be in the bundle. |

# NestZone backend

Self-hosted [Convex](https://convex.dev). One deployment serves every app version
in use, so changes only add (see [DEPRECATIONS.md](DEPRECATIONS.md)).

```
convex/          queries, mutations, actions, HTTP routes (http.ts), crons.ts
convex/lib/      auth and permission helpers, relations, Plus rules, files
changelog.json   the app's release notes, synced to the deployment
scripts/         one-off setup and connection checks
```

## Working on it

```bash
npm install
npx tsc --noEmit -p tsconfig.json                    # typecheck
npx convex deploy                                    # deploy
npx convex env set NAME value                        # secrets live on the server
npx convex run inbox:syncChangelog "$(cat changelog.json)"
npx convex run inbox:versionCensus '{}'              # which app versions are out there
```

Credentials come from `.env.local` (gitignored):
`CONVEX_SELF_HOSTED_URL` and `CONVEX_SELF_HOSTED_ADMIN_KEY`. A new deployment
also needs `node scripts/setup-auth-keys.mjs` once.

The environment variables and the rules each module follows are in
[CLAUDE.md](../CLAUDE.md), under "Commands" and "Backend notes". How the data
moved here from PocketBase is in the
[deploy runbook](../Docs/Convex-Migration/Backend-Deploy-Runbook.md).

## Never commit

`data/` (the old export holds real people's data), `.env.local`, keys, server
addresses or host details. This repository is public.

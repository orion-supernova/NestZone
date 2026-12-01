# NestZone: notes for coding agents

Read [CLAUDE.md](CLAUDE.md) first. It holds the architecture, navigation,
conventions, release process and backend rules, and it applies to any agent.

- Work on `dev`. `stage` is moved only by `deploy.sh`, and pushing it builds a release.
- One backend serves every installed app version: only add to it.
- This repository is public. Never commit keys, server addresses, host details
  or real people's names and user ids.

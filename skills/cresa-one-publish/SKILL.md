---
name: cresa-one-publish
description: >-
  Publish a website, app, dashboard, report, PDF, image, or folder to a live
  cresa.one URL with page metadata, a matching share card, chosen access, and
  verification. Use when asked to "publish this", "deploy this", "host this",
  "put this online", "make a website", "share this as a link", "create a
  webpage", or to prepare a Site with an offline dry run before publishing.
---

# Publish a Site

## Runtime

This skill shares one runtime with the core `cresa-one` skill: `../cresa-one/` relative to this skill's directory (Claude Code: `${CLAUDE_SKILL_DIR}/../cresa-one`). Below, `{core}` means that directory's absolute path. Do not copy helpers elsewhere.

This is the standalone copy, not the plugin. If `{core}` does not exist, install the core skill with `npx skills add cresadotone/skill --skill cresa-one`, adding `-g` when this skill is installed globally. Nothing here configures the MCP server: when a step needs it and the client does not list it, have the user add `https://mcp.cresa.one/mcp` first (Claude Code: `claude mcp add --transport http cresa-one https://mcp.cresa.one/mcp`, then `/mcp`).

- Run helpers with `bash`, for example `bash {core}/scripts/publish.sh --help`. On Windows use Git Bash; from PowerShell: `& "$env:ProgramFiles\Git\bin\bash.exe" {core}/scripts/publish.sh --help`.
- Offline preparation, help and `--dry-run` skip sign-in, version checks, setup and uploads. Use locally installed dependencies or a supplied share card. Stop after checking the requested files.
- For remote tools, connect `https://mcp.cresa.one/mcp` using the client's OAuth store. Explain permissions before sign-in. Sign-in alone never authorizes publication. If the user only asked to connect, stop after verifying the connection.
- Direct REST and local helpers use separate credentials. For account operations use `$CRESAONE_API_KEY` or `~/.cresaone/credentials`. Load credentials only for a requested live operation. Never print or request secrets in chat.
- On MCP versions before 0.5.0 or when the version is unknown, use the local publishing helpers for file transfers and edits. Always verify the saved file or live page. An upload URL alone proves no transfer. If the API omits `notifications.queued`, report invite delivery unverified even when `sent` lists recipients.
- Rules for version checks, reporting, and anything this page does not cover live in `{core}/SKILL.md`. Current product docs: https://cresa.one/docs. If docs and live API behavior disagree, trust the live API.

## Choose the helper

- HTML Site a person will open, share, or return to: `ship.sh` (default). It needs an account key and Python 3.10+.
- Raw files with no `index.html`, an anonymous 24-hour Site, or a Drive snapshot: `publish.sh`.
- Building a new page first: start from `{core}/templates/app-template.html` or `{core}/templates/plan-template.html` and read `{core}/templates/DESIGN.md`.

## Ship an HTML Site

1. Choose six inputs from what the Site does, in the user's language: slug, title, description, keywords, privacy, and share-card copy. Read `{core}/reference/ship.md` the first time you ship in a conversation. Nothing private may appear in the slug, title, or preview.
2. Ask before gating content. `--privacy private` (default) only sets noindex, no-referrer, and profile unlisting. Use `--access password` or `--access restricted --allow-emails a@example.com` when the page itself must be protected.
3. Run once:

```bash
bash {core}/scripts/ship.sh ./site --slug market-rent-calculator \
  --title "Market Rent Calculator – Compare scenarios" \
  --description "Compare market rent scenarios side by side." \
  --keywords "rent, calculator, cre" --privacy private
```

Add `--dry-run` to stage files, render the card, and write metadata without credentials or network calls. Set `CRESAONE_SITE_PASSWORD` instead of passing `--password` in argv.

4. Read the result. `ship: shipped. Every check passed.` means done. Exit 2 means the Site is live but a named check failed: fix the cause and rerun the same command. Look at `{out}/og.png` before reporting.
5. Report from `ship_result.*` and `ship-report.json`: URL, access, privacy, profile listing, and the returned expiry. Call a Site permanent only when `persistence=permanent`.

## Quick or raw-file publish

```bash
bash {core}/scripts/publish.sh ./report.pdf               # anonymous: expires, prints a claim URL
bash {core}/scripts/publish.sh ./dist --create --slug q3-board-pack --client claude
bash {core}/scripts/publish.sh --from-drive drv_123 --slug q3-board-pack
```

Read `publish_result.*` from stderr. For anonymous Sites, share the `https://` claim URL and tell them `publish.sh --claim {slug}` claims it once signed in. When a key file sits nearby with no saved key, publish.sh stops; save the key or pass `--anonymous`. Use `--check-slug name` before promising a URL.

## After publishing

Offer a health check (`cresa-one-site-health` skill). For later edits, rollbacks, comments, webhooks, renames, or status changes, use the `cresa-one-manage-sites` skill; for passwords, invite lists, lead capture, recipient links, and gate branding, use `cresa-one-site-access`.

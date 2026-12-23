---
name: cresa-one-site-health
description: >-
  Check whether a cresa.one Site is healthy: HTTP reachability, TLS
  certificate, finalized version or stuck upload, publish status, expiry,
  access gate versus policy, share image, traffic, and recent 404s; and see
  who viewed it, with time on page and scroll depth. Read-only. Use when
  asked "is my site up", "check my site", "why is my site broken", "is it
  still live", "did the publish work", "when does it expire", "who is
  visiting", "who viewed my site", or "how long did they spend on it".
---

# Check Site health

## Runtime

This skill shares one runtime with the core `cresa-one` skill: `../cresa-one/` relative to this skill's directory (Claude Code: `${CLAUDE_SKILL_DIR}/../cresa-one`). Below, `{core}` means that directory's absolute path. Do not copy helpers elsewhere.

This is the standalone copy, not the plugin. If `{core}` does not exist, install the core skill with `npx skills add cresadotone/skill --skill cresa-one`, adding `-g` when this skill is installed globally. Nothing here configures the MCP server: when a step needs it and the client does not list it, have the user add `https://mcp.cresa.one/mcp` first (Claude Code: `claude mcp add --transport http cresa-one https://mcp.cresa.one/mcp`, then `/mcp`).

- Run helpers with `bash`, for example `bash {core}/scripts/publish.sh --help`. On Windows use Git Bash; from PowerShell: `& "$env:ProgramFiles\Git\bin\bash.exe" {core}/scripts/publish.sh --help`.
- Offline preparation, help and `--dry-run` skip sign-in, version checks, setup and uploads. Use locally installed dependencies or a supplied share card. Stop after checking the requested files.
- For remote tools, connect `https://mcp.cresa.one/mcp` using the client's OAuth store. Explain permissions before sign-in. Sign-in alone never authorizes publication. If the user only asked to connect, stop after verifying the connection.
- Direct REST and local helpers use separate credentials. For account operations use `$CRESAONE_API_KEY` or `~/.cresaone/credentials`. Load credentials only for a requested live operation. Never print or request secrets in chat.
- On MCP versions before 0.5.0 or when the version is unknown, use the local publishing helpers for file transfers and edits. Always verify the saved file or live page. An upload URL alone proves no transfer. If the API omits `notifications.queued`, report invite delivery unverified even when `sent` lists recipients.
- Rules for version checks, reporting, and anything this page does not cover live in `{core}/SKILL.md`. Current product docs: https://cresa.one/docs. If docs and live API behavior disagree, trust the live API.

## Run the check

```bash
bash {core}/scripts/site-health.sh {slug}                       # or https://{slug}.cresa.one/
bash {core}/scripts/site-health.sh {slug} --json --range 30d     # machine-readable, 30-day analytics
bash {core}/scripts/site-health.sh https://example.com/ --slug {slug}   # custom domain
```

The helper only reads. Without a key it runs public checks only and says which owner checks it skipped. Exit 0 means healthy or warnings only; exit 2 means a check failed.

## Read the report

Each line is `OK`, `WARN`, `FAIL`, or `SKIP` with a check name:

| Check | Meaning when not OK | Next step |
| --- | --- | --- |
| `http` | DNS, connect, TLS, 404 (unpublished, disabled, never finalized), or 410 (expired) | Match with `status`, `version`, and `expiry` below |
| `tls` | Certificate invalid or expiring within 14 days | Custom domains: check DNS and SSL status (`cresa-one-domains` skill) |
| `status` | `pending`, `archived`, or `disabled` | Set `published` (`cresa-one-manage-sites` skill) only if the user wants it live |
| `version` | Nothing finalized, or an upload is still pending | Republish, or resume or cancel the pending upload (`cresa-one-manage-sites`) |
| `expiry` | Expired or expiring within 24 hours | Claim the Site or change its TTL (`cresa-one-manage-sites`) |
| `access`, `gate` | Policy and public response disagree, or an empty allowlist | Fix with the `cresa-one-site-access` skill, then rerun |
| `metadata`, `og-image` | Missing title or share image, or `ogImagePath` not published | `publish.sh --metadata-only` or republish with `og.png` |
| `analytics` | Recent 404 paths | Fix broken links or add the missing files, then republish |

`gate` recognizes password, restricted, and lead-capture gates. A bad publish that is otherwise healthy can be rolled back (`cresa-one-manage-sites`).

## Who viewed it

```bash
API=https://cresa.one/api/v1; AUTH="authorization: Bearer $CRESAONE_API_KEY"
curl -sS "$API/publishes/{slug}/viewers?limit=50" -H "$AUTH" |
  jq '{identifiedViewers,anonymousVisitors,engagement,viewers:[.viewers[]|{email,verified,views,lastSeenAt,topPaths,country,engagement}]}'
```

- Identified viewers are restricted and lead viewers plus anyone who opened a recipient link. Anonymous visitors are only counted. `verified:false` means the email was never confirmed. Follow `nextCursor` for more.
- `engagement` (`trackedViews`, `totalSeconds`, `averageSeconds`, `maxScrollDepth`) stays at zero until the owner turns on `trackEngagement` (`cresa-one-site-access` skill). Anonymous viewers who send Do Not Track or Global Privacy Control are never tracked.
- Lead form submissions: `GET $API/publishes/{slug}/data/leads`. Open viewer comments: `GET $API/publishes/{slug}/comments`.

## Report

Lead with the overall result and the URL. List each warning or failure with its next step. Do not change the Site unless the user asks; then use the skill named in the table and run this check again.

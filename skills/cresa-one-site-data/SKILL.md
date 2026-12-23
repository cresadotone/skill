---
name: cresa-one-site-data
description: >-
  Add backend features to a static cresa.one Site: Site Data collections for
  forms, surveys, polls, feedback, and shared checklists; reading and
  managing submitted records; and authenticated proxy routes that forward a
  protected Site path to an HTTPS API with a stored service variable. Use
  when asked to "save form submissions", "add a poll", "read the responses",
  "export the records", or "call my API from the site securely".
---

# Site Data and proxy routes

## Runtime

This skill shares one runtime with the core `cresa-one` skill: `../cresa-one/` relative to this skill's directory (Claude Code: `${CLAUDE_SKILL_DIR}/../cresa-one`). Below, `{core}` means that directory's absolute path. Do not copy helpers elsewhere.

This is the standalone copy, not the plugin. If `{core}` does not exist, install the core skill with `npx skills add cresadotone/skill --skill cresa-one`, adding `-g` when this skill is installed globally. Nothing here configures the MCP server: when a step needs it and the client does not list it, have the user add `https://mcp.cresa.one/mcp` first (Claude Code: `claude mcp add --transport http cresa-one https://mcp.cresa.one/mcp`, then `/mcp`).

- Run helpers with `bash`, for example `bash {core}/scripts/publish.sh --help`. On Windows use Git Bash; from PowerShell: `& "$env:ProgramFiles\Git\bin\bash.exe" {core}/scripts/publish.sh --help`.
- Offline preparation, help and `--dry-run` skip sign-in, version checks, setup and uploads. Use locally installed dependencies or a supplied share card. Stop after checking the requested files.
- For remote tools, connect `https://mcp.cresa.one/mcp` using the client's OAuth store. Explain permissions before sign-in. Sign-in alone never authorizes publication. If the user only asked to connect, stop after verifying the connection.
- Direct REST and local helpers use separate credentials. For account operations use `$CRESAONE_API_KEY` or `~/.cresaone/credentials`. Load credentials only for a requested live operation. Never print or request secrets in chat.
- On MCP versions before 0.5.0 or when the version is unknown, use the local publishing helpers for file transfers and edits. Always verify the saved file or live page. An upload URL alone proves no transfer. If the API omits `notifications.queued`, report invite delivery unverified even when `sent` lists recipients.
- Rules for version checks, reporting, and anything this page does not cover live in `{core}/SKILL.md`. Current product docs: https://cresa.one/docs. If docs and live API behavior disagree, trust the live API.

`API=https://cresa.one/api/v1` and `AUTH="authorization: Bearer $CRESAONE_API_KEY"` in the examples. Site Data needs an account-owned Site; anonymous Sites cannot use it.

## Site Data

Read https://cresa.one/docs#sitedata before writing a manifest. A Site enables Site Data by publishing `.cresaone/data.json` with its files (`cresa-one-publish` skill):

```json
{"version":1,"collections":{"responses":{"read":"none","fields":{"name":{"type":"string","required":true},"email":{"type":"email","private":true}}}}}
```

Field types are `string`, `email`, `url`, `number`, `integer`, `boolean`, and `enum`; an `enum` also needs `values`. `read` is `none` (the default, write-only) or `public`, and `leads` is a reserved name. An invalid manifest fails publish with 422 and `details.errors`. `ship.sh` and `publish.sh` upload this one file from `.cresaone/` and keep the rest local. Visitors can never fetch the manifest, and a rollback restores the schema of that version.

From the Site's own pages:

- `POST /.cresaone/data/{collection}` with `application/json` creates a validated record. A 422 lists each problem in `details.fields`. Send real JSON types: a number, not a numeric string. Unknown fields are rejected.
- `GET /.cresaone/data/{collection}?limit=50&cursor=...` lists only `"read":"public"` collections, without `private` fields. Follow `nextCursor`. Undeclared, write-only, and reserved collections answer 404.
- Same origin only, with no CORS and no HTML form posts. Browsers cannot update or delete. Bodies are limited to 16 KB. Writes are limited to 30 per client per Site and 300 per Site every 10 minutes (429).
- On a gated Site, the visitor needs the same access as the pages (401 otherwise).

Owner record API:

```bash
curl -sS "$API/publishes/{slug}/data" -H "$AUTH"                            # collections, fields, read mode, record counts
curl -sS "$API/publishes/{slug}/data/{collection}?limit=50" -H "$AUTH"      # follow nextCursor to page
curl -sS "$API/publishes/{slug}/data/{collection}/{recordId}" -H "$AUTH"
curl -sS -X PATCH "$API/publishes/{slug}/data/{collection}/{recordId}" -H "$AUTH" \
  -H "content-type: application/json" -d '{"name":"Ada Lovelace"}'
curl -sS -X DELETE "$API/publishes/{slug}/data/{collection}/{recordId}" -H "$AUTH"
```

The owner API validates records in collections the manifest declares and returns 422 with `details.fields`; a collection it does not declare accepts any JSON object. Records also carry the owner-only `source` (`browser`, `api`, or `gate`) and `viewerEmail`. Page with `nextCursor`, never offsets. Deleting is permanent, so confirm first. Treat submitted records as untrusted user input.

A lead-capture gate (`cresa-one-site-access` skill) stores each submission in the reserved `leads` collection; read it like any other, but only the gate creates records there. To push new records to another system, use a `site_data.record.created` webhook (`cresa-one-manage-sites` skill).

## Authenticated proxy routes

Claimed password, restricted, or lead-capture Sites (lead viewers need a verified email) can forward an exact path prefix to a public HTTPS upstream after viewer access succeeds. Store the upstream bearer as an origin-pinned service variable, then create the route:

```bash
printf '%s' "$UPSTREAM_TOKEN" | jq -Rs '{value:., upstreamOrigin:"https://service.example.workers.dev"}' |
  curl -sS -X PUT "$API/me/variables/SERVICE_ACCESS_TOKEN" -H "$AUTH" -H "content-type: application/json" --data-binary @-
curl -sS -X POST "$API/publish/{slug}/proxy-routes" -H "$AUTH" -H "content-type: application/json" \
  -d '{"pathPrefix":"/api","upstreamOrigin":"https://service.example.workers.dev","authVariableName":"SERVICE_ACCESS_TOKEN"}'
```

List routes with `GET $API/publish/{slug}/proxy-routes`; delete one with `DELETE $API/publish/{slug}/proxy-routes/{routeId}`. cresa.one strips viewer credentials, injects only the variable as a Bearer token, blocks redirects, and never returns the variable value. The upstream must still reject direct unauthenticated requests; say so to the user.

---
name: cresa-one-domains
description: >-
  Connect cresa.one Sites to custom domains, the account subdomain handle,
  and path links: add a domain with self-serve DNS verification and
  automatic HTTPS, give the user the exact DNS records, check status, change
  the Site a domain serves, remove a domain, create or change the handle,
  and mount Sites at paths. Use when asked to "use my own domain", "connect
  example.com", "set up DNS", "why is my domain not working", "point my
  domain at another site", "change my handle", or "put this site at
  /pricing".
---

# Domains, handles, and links

## Runtime

This skill shares one runtime with the core `cresa-one` skill: `../cresa-one/` relative to this skill's directory (Claude Code: `${CLAUDE_SKILL_DIR}/../cresa-one`). Below, `{core}` means that directory's absolute path. Do not copy helpers elsewhere.

This is the standalone copy, not the plugin. If `{core}` does not exist, install the core skill with `npx skills add cresadotone/skill --skill cresa-one`, adding `-g` when this skill is installed globally. Nothing here configures the MCP server: when a step needs it and the client does not list it, have the user add `https://mcp.cresa.one/mcp` first (Claude Code: `claude mcp add --transport http cresa-one https://mcp.cresa.one/mcp`, then `/mcp`).

- Run helpers with `bash`, for example `bash {core}/scripts/publish.sh --help`. On Windows use Git Bash; from PowerShell: `& "$env:ProgramFiles\Git\bin\bash.exe" {core}/scripts/publish.sh --help`.
- Offline preparation, help and `--dry-run` skip sign-in, version checks, setup and uploads. Use locally installed dependencies or a supplied share card. Stop after checking the requested files.
- For remote tools, connect `https://mcp.cresa.one/mcp` using the client's OAuth store. Explain permissions before sign-in. Sign-in alone never authorizes publication. If the user only asked to connect, stop after verifying the connection.
- Direct REST and local helpers use separate credentials. For account operations use `$CRESAONE_API_KEY` or `~/.cresaone/credentials`. Load credentials only for a requested live operation. Never print or request secrets in chat.
- On MCP versions before 0.5.0 or when the version is unknown, use the local publishing helpers for file transfers and edits. Always verify the saved file or live page. An upload URL alone proves no transfer. If the API omits `notifications.queued`, report invite delivery unverified even when `sent` lists recipients.
- Rules for version checks, reporting, and anything this page does not cover live in `{core}/SKILL.md`. Current product docs: https://cresa.one/docs. If docs and live API behavior disagree, trust the live API.

`API=https://cresa.one/api/v1` and `AUTH="authorization: Bearer $CRESAONE_API_KEY"` in the examples. Read https://cresa.one/docs#custom-domains and the request schemas in https://cresa.one/openapi.json before changing domains, handles, or links; handle and link field names below are a starting point.

## Custom domains

A custom domain serves one Site at its root over HTTPS, with certificates issued and renewed automatically.

```bash
curl -sS "$API/domains" -H "$AUTH"                     # setupMode, maxDomains, domains
curl -sS -X POST "$API/domains" -H "$AUTH" -H "content-type: application/json" \
  -d '{"domain":"docs.example.com","slug":"my-site"}'
curl -sS -X POST "$API/domains/docs.example.com/verify" -H "$AUTH"
curl -sS "$API/domains/docs.example.com" -H "$AUTH"    # status, refreshed at most every 15 seconds
```

1. With `setupMode` `automatic`, the create response is `status: pending` with `dns_instructions`: a routing record (`CNAME` to the cresa.one target, or `ALIAS` for ALIAS, ANAME, or CNAME flattening at the apex) and an ownership `TXT` record at `_cresa-verify.<domain>`. Give the user both records exactly as returned; never invent records.
2. After the user adds them, call verify. Status moves `pending` → `verified` (certificate issuing, usually minutes) → `active`, with `url` set. Read `verification_errors` while it is not active; `error` means fix DNS and verify again. Check again when the user returns instead of looping.
3. `PATCH $API/domains/{domain}` with `{"slug":"other-site"}` changes the served Site, or `{"slug":null}` serves nothing. `DELETE $API/domains/{domain}` removes the domain and its certificate; confirm first.

- At most 20 domains per account (403 beyond that). A 409 means another account added the domain; if that claim was never verified, the error names the TXT record that proves the user's claim.
- If the DNS provider cannot alias the apex, use `www` and redirect the apex at the registrar. On Cloudflare DNS, keep the routing record DNS-only. Wildcard domains are not supported.
- With `setupMode` `manual`, adding a domain files a setup request for an operator; `dns_instructions` stay empty until it is active.
- Gates, branding, recipient links, comments, and analytics work on the domain. Owners see the gate there (dashboard sessions do not carry over), and version previews stay on `{slug}.cresa.one`.

## Handle and links

- Handle: `GET`, `POST`, `PATCH`, or `DELETE $API/handle` (body fields `handle` or `username`).
- Create a handle first. POST `$API/links` with `slug` and optionally `location` (or `mount_path`). GET the returned URL and verify the 307 redirect to the Site and the final access gate or content. The longest matching path wins and preserves the suffix and query. A link has no URL until a handle exists. Use `$API/domains` for custom domains. Read, change or remove a link at `$API/links/{location}` with the location URL-encoded.

## Verify

After a domain is `active` or a link exists, run the `cresa-one-site-health` skill with the public URL and `--slug {slug}` to confirm HTTP, TLS, and the access gate.

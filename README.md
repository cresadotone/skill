# cresa.one

<img src="assets/logo.svg" width="64" height="64" alt="cresa.one logo">

Publish Sites with verified access, metadata, and share cards. Keep project files in private account-owned Drives. Includes publishing helpers, app templates, and editable decision pages.

Marketplace install instructions below apply after this release reaches the public mirror. To preview an unreleased branch, use the local checkout instructions.

The plugin and hosted services update separately. Check the connected server version and verify each result. Older servers can report an accepted upload before bytes transfer or list invitees without sending mail.

The [Privacy](https://cresa.one/privacy) page requires the updated web app. If unavailable, review the permission summary below before connecting.

## Choose a workflow

- Offline preparation uses `ship.sh --dry-run` with local dependencies. Skip sign-in, update checks and uploading.
- For live MCP tools connect to `https://mcp.cresa.one/mcp` over Streamable HTTP. Use client OAuth for read-only or full access. Connection alone never authorizes a publish. A welcome Site is optional and requires a request.
- Shell helpers and REST use separate API credentials for account operations. Never paste keys into chat.
- Use `tools/list` for 32 named tools. 26 are visible to the model and six are reserved for MCP Apps. Code Mode uses `search`, `describe` and `execute`. There is no `call_tool_chain`. For a read-only example pass `async () => { const r = await cresa.listSites({}); return r.publishes.map((s) => s.slug); }` as `code`.

## Claude Code plugin

```text
/plugin marketplace add cresadotone/skill
/plugin install cresa-one@cresa-one
```

The plugin ships focused skills that share one bundled runtime:

| Skill | Use it to |
| --- | --- |
| `/cresa-one:publish` | Publish a website, app, report, or files with metadata, a share card, access, and verification |
| `/cresa-one:manage-sites` | Find, update, roll back, retag, rename, archive, claim, recover, or delete existing Sites; act on viewer comments; set up webhooks |
| `/cresa-one:site-health` | Run a read-only check: HTTP, TLS, finalize state, status, expiry, access gate, share image, traffic, 404s; list viewers and engagement |
| `/cresa-one:site-access` | Set a password, restrict to emails or domains, add a lead-capture gate, send invites or tracked recipient links, turn on view alerts, engagement, or comments, brand the gate, toggle link previews |
| `/cresa-one:drive` | Store and share private files in Drives with scoped, revocable tokens |
| `/cresa-one:domains` | Connect custom domains with automatic HTTPS and manage the handle and path links |
| `/cresa-one:site-data` | Collect form records with Site Data and forward protected paths with proxy routes |
| `/cresa-one:cresa-one` | The complete core skill and shared runtime |
| `/cresa-one:setup` | Connect through OAuth and optionally publish a requested first Site |
| `/cresa-one:creating-sites` | Publish and update one HTML Site in place with CreateSite and EditSite, then files, skills, lead capture, and view alerts |
| `/cresa-one:saving-notes` | Save, update, find, and delete private Markdown notes in the default Drive with SaveNote, UpdateNote, GetNotes, and DeleteNote |

`/cresa-one:status` shows bundled versions and helper paths. Agents also choose these skills automatically from the request. Update through the plugin manager:

```text
/plugin marketplace update cresa-one
/plugin update cresa-one@cresa-one
/reload-plugins
```

## Codex plugin

```bash
codex plugin marketplace add cresadotone/skill
codex plugin add cresa-one@cresa-one
```

Codex reads `.codex-plugin/plugin.json` and `.mcp.json` inside `plugins/cresa-one/`. The native loader also discovers the SessionStart hook. Keep portable descriptors separate. A root `plugin.json` can shadow the native manifest. Verify 11 skills, one server and one hook after updating. OAuth uses the client sign-in store.

```bash
codex plugin marketplace upgrade cresa-one
codex plugin add cresa-one@cresa-one
```

## Claude app plugin (chat and Cowork)

In claude.ai or the Claude desktop app, open **Customize > Plugins**, select **Add > Add marketplace**, enter `cresadotone/skill`, then add **cresa.one**. Skills load in chat and Cowork. The remote MCP server is listed under **Connectors** on the plugin's page; connect it there if Claude has not already asked you to sign in. Cowork also loads the `publisher` agent and the session hook, which chat skips. The plugin then reaches Claude Code on the same account as a synced plugin.

## ChatGPT plugin

For clients that accept a portable ZIP, put `portable/plugin.json` and `portable/mcp.json` at the archive root alongside `assets/`, `skills/` and `README.md` from `plugins/cresa-one/`. Maintainers can build it from the product repo with `python3 scripts/sync-skill.py --portable-zip /tmp/cresa-one.zip` using a new output path. Upload through the client's plugin manager if available. Verify OAuth and tool discovery after import.

## Cursor plugin

Cursor loads this repository through `.cursor-plugin/plugin.json` at the repo root and through `.cursor-plugin/marketplace.json`. Those manifests point at the same skills, status command, publisher agent, publishing rule, hook, and MCP config as the package. One install includes the skills and the remote MCP server, which Cursor discovers in the package's `mcp.json`. If Cursor shows no cresa-one server after install, add `https://mcp.cresa.one/mcp` in Cursor's MCP settings. The MCP server is remote, so the package does not use `${PLUGIN_ROOT}` and does not declare a token variable. Cursor does not expand `${PLUGIN_ROOT}`; when a path is required it expands `${CURSOR_PLUGIN_ROOT}`.

From a checkout of this repo, copy `plugins/cresa-one` to `~/.cursor/plugins/local/cresa-one`, reload Cursor, and confirm it in Customize. That folder is also a complete plugin on its own (`.cursor-plugin/plugin.json` and `mcp.json`). Sign in when Cursor asks.

Claude Code and Codex marketplaces install the same self-contained `plugins/cresa-one/` package. It includes the canonical skill and runtime under `skills/cresa-one/`, the focused skills beside it (each one `SKILL.md` that runs `../cresa-one/scripts/`), matching assets, a plugin-specific status command, and the remote MCP server. Plugin release metadata lives in [plugin.config.json](plugin.config.json); skill versions are tracked separately.

`npx skills add` can install the same focused skills without the plugin, named `cresa-one-publish`, `cresa-one-drive`, and so on so they never replace your own skills. The other standalone channels below install the single `cresa-one` skill, which already covers every workflow: archives, Hermes, and uploaded skills hold one skill folder and cannot reach a sibling runtime.

### Test a local checkout

From the private repository root, replace the marketplace source with `./skill` in either platform's add command. For Claude: `/plugin marketplace add ./skill`; for Codex: `codex plugin marketplace add ./skill`. In a checkout of the public mirror, use `.`. Cursor: copy `plugins/cresa-one` to `~/.cursor/plugins/local/cresa-one`, or load the checkout whose `.cursor-plugin/marketplace.json` lists `plugins/cresa-one`. These commands register a local marketplace; use the public source when installing a released version.

### Preview gallery

Local renders of the actual bundled templates; example data is labeled. [Full plugin guide and gallery](PLUGIN.md) · [Asset provenance](assets/README.md).

![Bundled app template with example data](assets/screenshot-app.png)

![Editable Site launch review example](assets/screenshot-plan.png)

![Share card generated by the bundled helper](assets/screenshot-share-card.png)

## Standalone skill install

All 11 skills, the core one and ten focused ones:

```bash
npx skills add cresadotone/skill --skill "*" -g
```

Only the core skill, which covers every workflow by itself:

```bash
npx skills add cresadotone/skill --skill cresa-one -g
```

Update whatever you installed with `npx skills update -g`. The focused skills need the core skill beside them. If you already use the plugin, skip this section: it includes all 11, and installing both lists each one twice. The standalone skills do not add the remote MCP server; see [Remote MCP server](#remote-mcp-server).

Or the core skill without npm, on macOS and Linux:

```bash
curl -fsSL https://cresa.one/install.sh | bash
```

On Windows, in PowerShell (Windows PowerShell 5.1 or PowerShell 7):

```powershell
irm https://cresa.one/install.ps1 | iex
```

The fallback installers also install `/cresa-one` for Claude Code/Cowork. Typing `/cresa-one` checks live skill metadata and automatically runs the hosted installer for the platform when a newer version exists, so local skill files, helper scripts, bundled `jq`, and the command update together.

The standalone installers do not update plugin caches. Use the platform's plugin update commands when installed through a marketplace.

### Windows

| Part | Windows support |
| --- | --- |
| Install | `install.ps1` installs to `%USERPROFILE%\.claude\skills\cresa-one` with a checksum-verified `bin\jq.exe`, the `/cresa-one` command, and both portable archives. Running `install.sh` from Git Bash hands off to it. |
| Helpers | `ship.sh`, `publish.sh`, `drive.sh`, and `site-health.sh` run in Git Bash (bundled with Git for Windows, which Claude Code on Windows requires). They convert paths for native `curl`, `jq.exe`, and Python and accept `python3`, `python`, or `py -3`. |
| Auto-update | `/cresa-one` runs `install.ps1` through PowerShell on Windows and `install.sh` elsewhere. |
| Plugins | Claude Code, Codex, and Cursor plugins install through their plugin managers on every platform. |
| Not supported | Symlinks into other agents' skill folders (copy the folder instead), and Windows on Arm without x64 emulation (no native jq build). |

Each fallback install/update also packages portable archives at `~/.claude/skills/cresa-one/packages/` (`%USERPROFILE%\.claude\skills\cresa-one\packages\` on Windows):

- `cresa-one-{version}.skill`
- `cresa-one-{version}.zip`

Installer output includes `present files to the user` followed by both paths so agents can attach or reveal them for quick installation in Claude Desktop, Codex, or similar apps.

### Install in Hermes

Direct from the public GitHub skill repo:

```bash
hermes skills install cresadotone/skill/hermes/productivity/cresa.one
```

Or via the well-known endpoint on `cresa.one`:

```bash
hermes skills install well-known:https://cresa.one/.well-known/skills/cresa.one
```

## Docs

Full documentation: **https://cresa.one/docs**

## Complete Site publishing

Version 1.30.0 includes `ship.sh`, `site-health.sh`, `inject-meta.py`, `og-card.py`, and `reference/ship.md` in every install and portable archive. For authenticated HTML Sites:

```bash
bash ./cresa-one/scripts/ship.sh ./site --slug market-rent-calculator \
  --title "Market Rent Calculator" --description "Compare market rent scenarios." \
  --privacy private --access restricted --allow-emails viewer@example.com
```

Ship reserves new protected Sites without publishing content, verifies access before upload, and checks metadata and profile listing. `--dry-run` prepares local deliverables without network calls. `--privacy private` controls indexing/referrers and unlisting; access still needs `--access` when the page must be gated.

## Site health

```bash
bash ./cresa-one/scripts/site-health.sh market-rent-calculator
```

Read-only report on HTTP, TLS and certificate expiry, publish status, finalized or pending versions, expiry, access gate (password, restricted, or lead capture) versus policy, share image, traffic, and recent 404 paths. Public checks need no key; owner checks use the account API key. Add `--json` for machine-readable output.

## Viewers, feedback, and rollback

The skill also teaches agents to:

- roll a Site back to an earlier finalized version with no re-upload;
- gate a Site behind a lead-capture form, email the owner when identified viewers open it, and list those viewers;
- send each person a tracked, revocable recipient link;
- turn on engagement tracking and viewer comments, then work through comments: revise, republish, reply, and resolve;
- brand the access gate, set up signed webhooks, and connect custom domains with automatic HTTPS.

## Remote MCP server

The plugin configures the remote MCP server at `https://mcp.cresa.one/mcp` (Streamable HTTP). Sign in with an emailed cresa.one code. The plugin asks for read and write. The consent page lets you grant read-only instead, and a later change asks you to allow writes. Claude Code reads `.mcp.json` and then `/mcp`. Codex reads `.mcp.json` with OAuth discovery. Cursor reads `mcp.json`. The package contains no API key or token. The connection is a revocable API key whose secret stays in the client. Clients that only have the standalone skill, such as Claude.ai, still add the URL as a custom connector. Deletes, access changes, and other sensitive actions wait for a person to approve them.

## Site Metadata

Use the skill's `publish.sh --metadata-only --slug {slug}` helper, or `PATCH /api/v1/publish/{slug}/metadata`, to update dashboard/UI title, description, and share-preview image without re-uploading HTML. Put `og.png` in the Site directory and set `--og-image-path /og.png`; Drive-only files are private and are not public OG image URLs.

## Media Types

The publish and Drive helpers preserve common web content types, including AVIF/WebP/HEIC/TIFF images, MP4/MOV/WebM video, FLAC/AIFF/ALAC/M4A/AAC/WAV/MP3/OGG/Opus/MIDI audio, fonts, WebAssembly, web manifests, archives, structured data, SQLite/parquet files, and glTF/GLB/USDZ/STL models.

## Design system & templates

- `cresa-one/templates/` - the SF Ownership Desk design system (`DESIGN.md`) plus production single-file templates: `app-template.html` (near-black mono app skeleton with themes, ⌘K command bar, table/board views, drawer, keyboard layer) and `plan-template.html` (interactive plan/decision page). The bundled `og-image.py` generates share cards in the same design language. See `cresa-one/templates/README.md` for scaffolding steps.

## Examples

- `examples/terminal-instrument/` - optional pattern for consistent self-contained apps with a shared shell, config-driven runtime, and Open Graph image generator.

## Source

This public skill bundle is synced from the private cresa.one product repo. Make changes in the private repo under `skill/`; the public `cresadotone/skill` repo is the mirror used for installs.

## License

MIT

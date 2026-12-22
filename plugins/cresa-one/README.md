# cresa.one plugin

Publish Sites with verified access, metadata, and share cards; manage, roll back, health-check, and protect them with lead capture, tracked links, and viewer comments. Keep project files in private account-owned Drives.

The plugin and hosted services update separately. Check the connected server version and verify each result. Older servers can report an accepted upload before bytes transfer or list invitees without sending mail.

The [Privacy](https://cresa.one/privacy) page requires the updated web app. If unavailable, review the permission summary below before connecting.

## Choose a workflow

- Offline preparation uses `ship.sh --dry-run` with local dependencies. Skip sign-in, update checks and uploading.
- For live MCP tools connect to `https://mcp.cresa.one/mcp` over Streamable HTTP. Use client OAuth for read-only or full access. Connection alone never authorizes a publish. A welcome Site is optional and requires a request.
- Shell helpers and REST use separate API credentials for account operations. Never paste keys into chat.
- Use `tools/list` for 32 named tools. 26 are visible to the model and six are reserved for MCP Apps. Code Mode uses `search`, `describe` and `execute`. There is no `call_tool_chain`. For a read-only example pass `async () => { const r = await cresa.listSites({}); return r.publishes.map((s) => s.slug); }` as `code`.

## Start here

Ask your agent to prepare a local website, publish a report, check a Site, or store files in a Drive. For preparation without publishing, ask for an **offline dry run**.

- “Prepare this site for cresa.one with metadata and a share card. Dry run only.”
- “Restrict this Site, add a lead-capture gate, and verify access.”
- “Check Site health, roll a version back, or store files in a Drive.”

## Skills

Claude Code exposes each skill as `/cresa-one:<name>`; Codex lists the same skills as `cresa-one:<name>`. Agents also pick them automatically from the request.

| Skill | Use it to |
| --- | --- |
| `/cresa-one:publish` | Publish a website, app, report, or files with metadata, a share card, access, and verification |
| `/cresa-one:manage-sites` | Find, update, roll back, retag, rename, archive, claim, recover, or delete existing Sites; act on viewer comments; set up webhooks |
| `/cresa-one:site-health` | Run a read-only check: HTTP, TLS, finalize state, status, expiry, access gate, share image, traffic, 404s; list viewers and engagement |
| `/cresa-one:site-access` | Set a password, restrict to emails or domains, add a lead-capture gate, send invites or tracked recipient links, turn on view alerts, engagement, or comments, brand the gate, or reopen a Site |
| `/cresa-one:drive` | Store, read, import, export, and share private files in Drives with scoped tokens |
| `/cresa-one:domains` | Connect custom domains with self-serve DNS verification and automatic HTTPS, manage the handle and path links |
| `/cresa-one:site-data` | Collect form and poll records with Site Data, and forward protected paths with proxy routes |
| `/cresa-one:cresa-one` | The complete core skill: every workflow, version checks, and the shared runtime. Plugin sign-in is the emailed code |
| `/cresa-one:setup` | Connect through OAuth and optionally publish a requested first Site |
| `/cresa-one:creating-sites` | Publish and update one HTML Site in place with CreateSite and EditSite, then files, skills, lead capture, and view alerts |
| `/cresa-one:saving-notes` | Save, update, find, and delete private Markdown notes in the default Drive with SaveNote, UpdateNote, GetNotes, and DeleteNote |

`/cresa-one:status` reports bundled versions and helper paths. Claude Code and Cursor also load the `publisher` agent (`cresa-one:publisher`). Cursor loads the publishing rule.

## Included

The focused skills are thin guides. They all run the one runtime inside `skills/cresa-one/`, so helpers are never duplicated:

- `skills/cresa-one/scripts/ship.sh`: prepare HTML, generate share cards, configure and verify access, publish, and check saved settings.
- `publish.sh`: publish files or update a Site's metadata.
- `site-health.sh`: read-only health report for one Site.
- `drive.sh`: manage private Drive files and scoped Drive tokens.
- App and editable decision-page templates, share-card templates, and shipping reference docs.

Paths above are relative to the installed plugin directory. Each focused skill finds the runtime at `../cresa-one/` from its own directory; do not assume the user's working directory is the plugin.

## Requirements and access

Core helpers use Bash, curl, and jq. On Windows they run in Git Bash, which Claude Code on Windows already requires. Complete Site preparation requires Python 3.10+ (`python3`, `python`, or `py -3`). Share-card rendering optionally uses Playwright with Chromium; Pillow is the fallback.

Anonymous Sites are temporary. Owner-managed publishing, metadata, access, and Drive operations require a cresa.one account. This plugin configures `https://mcp.cresa.one/mcp` over Streamable HTTP. Connect through the client and complete OAuth using an emailed cresa.one code. The plugin asks for read and write. The consent page lets you grant read-only instead, and a later change asks you to allow writes. The plugin files contain no API key, token, or client secret. Sign-in stores a revocable API key on the account; you never see or paste the secret. A Drive owner can share one Drive or folder with another agent through a scoped, revocable Drive token. Keep credentials in the client's sign-in store, never in chat. Deletes, access changes, and other sensitive MCP actions still wait for a person to approve them; the core skill's "Remote MCP server" section lists those actions.

The desktop package includes skills and remote server configuration. Check the server list and sign-in status separately. A standalone skill installation only supplies local instructions and helpers.

## Permissions

Say these before the first live call. The OAuth consent page shows the same facts. The plugin asks for read and write. The consent page lets you grant read-only instead, and a later change asks you to allow writes.

- **Read.** Read your cresa.one account: Sites, Drives, domains, analytics, viewers, and profile.
- **Change.** Change your cresa.one account when you allow it: publish, update, and share Sites and Drives. Deletes, access changes, Drive shares, secret variables, and API keys still wait for your approval.
- **Send.** Send what you publish to cresa.one, which hosts it. The plugin files contain no API key.
- **Sign-in.** Sign-in is an emailed cresa.one code. Your client stores the connection. You never see or paste the secret.

## Tool permissions

Choose when the agent is allowed to use these tools in Manual mode. In Auto mode, an automated check blocks actions it flags as risky; otherwise, the agent may act without asking, even for tools set to "Needs approval." To have the agent ask in Auto mode too, choose "Always ask" on a tool's row.

Every model-facing tool defaults to ask (`defaultUserPermission`). The generated `tool-permissions.json` lists the section, that default, `taskSupport: forbidden`, and the host line for each tool. App-only tools are hidden from the model.

- **Safety and access.** Can send data to cresa.one.
- **Capabilities.** In-chat UI.
- **Sign-in.** Required.
- **ShowContent.** Loads its code, images, and other files from cresa.one.
- **manage_files.** Sends data to cresa.one and loads its code from cresa.one.

## Chat UI

`show_site` returns a Site, or the recent Sites, as structured JSON. Hosts that implement MCP Apps (`ui://` resources, `text/html;profile=mcp-app`) also draw that result as an interactive card with Open, Refresh, and Report. After a requested first publish, setup calls `show_site` with `onboarding: true` so the card shows Open my Site, then Update this Site, and later Copy link. Hosts without MCP Apps still get the JSON, and the setup skill gives them the same steps in text. The card is served by `https://mcp.cresa.one/mcp`; the plugin package does not embed a second UI.

`--privacy private` controls search indexing, referrer policy, and profile listing. Select `--access password` or `--access restricted` when content must be gated. Ship checks protected access before upload and reports the actual expiry returned by the service.

## Preview gallery

These are local renders of bundled templates, not live account records or marketplace UI screenshots.

![App template with clearly labeled sample data](assets/screenshot-app.png)

![Editable Site launch review with example decisions](assets/screenshot-plan.png)

![Open Graph card rendered by the bundled helper](assets/screenshot-share-card.png)

## Install and update

One install per client includes the skills, the `status` command, the `publisher` agent, a session hook that only prints context, and the remote MCP server. Cursor also loads one publishing rule. Sign in when the client asks. Nothing in this package is an API key. The logo and icon are the existing cresa.one artwork.

Marketplace installs below apply after this release reaches the public mirror. Full local-checkout steps: [public README](https://github.com/cresadotone/skill#readme).

### Claude Code

Claude Code reads `.claude-plugin/plugin.json`, `.mcp.json`, `skills/`, `commands/`, `agents/`, and `hooks/hooks.json` inside `plugins/cresa-one`. The session hook does not make network calls. `network.hosts` lists `cresa.one` and `*.cresa.one` for the client's sandbox listing; it does not grant access by itself.

```text
/plugin marketplace add cresadotone/skill
/plugin install cresa-one@cresa-one
```

Then run `/mcp` and sign in. Update with `/plugin marketplace update cresa-one`, `/plugin update cresa-one@cresa-one`, and `/reload-plugins`.

### Codex

Codex reads `.codex-plugin/plugin.json` and `.mcp.json` inside `plugins/cresa-one/`. The native loader also discovers the SessionStart hook. Keep portable descriptors separate. A root `plugin.json` can shadow the native manifest. Verify 11 skills, one server and one hook after updating. OAuth uses the client sign-in store.

```bash
codex plugin marketplace add cresadotone/skill
codex plugin add cresa-one@cresa-one
```

Start a new task after installing or updating. Update with `codex plugin marketplace upgrade cresa-one`, then `codex plugin add cresa-one@cresa-one`.

### Cursor

Cursor reads `.cursor-plugin/plugin.json` and discovers `mcp.json` inside the package. Reload after installing a new version. Confirm all 11 skills and check the server entry before adding any manual connection.

From a checkout, copy `plugins/cresa-one` to `~/.cursor/plugins/local/cresa-one`, then reload Cursor and install it from Customize. The repository root is also a Cursor plugin (`.cursor-plugin/plugin.json`) and a marketplace (`.cursor-plugin/marketplace.json`). Both point at the same package. Sign in when Cursor asks.

### Claude app (chat and Cowork)

In claude.ai or the Claude desktop app, open **Customize > Plugins**, select **Add > Add marketplace**, enter `cresadotone/skill`, then add **cresa.one**. Skills load in chat and Cowork; commands load as skills in chat. The MCP server is listed under **Connectors** on the plugin's page: connect it there if Claude has not already asked you to sign in. Cowork also loads the `publisher` agent and the session hook; chat skips both. A plugin added to your account also reaches Claude Code as a synced plugin at the next session start. On Team and Enterprise plans, an Owner controls which marketplaces members can add and adds the plugin's connector for the organization.

### ChatGPT

For clients that accept a portable ZIP, put `portable/plugin.json` and `portable/mcp.json` at the archive root alongside `assets/`, `skills/` and `README.md` from `plugins/cresa-one/`. Maintainers can build it from the product repo with `python3 scripts/sync-skill.py --portable-zip /tmp/cresa-one.zip` using a new output path. Upload through the client's plugin manager if available. Verify OAuth and tool discovery after import.

The standalone hosted installers (`install.sh`, `install.ps1`) manage a separate skill installation and do not update plugin caches.

### Other clients

**Grok Bot** can list skills without tools. In Connect Apps, inspect the connector separately. If absent, use **Add a custom connector** with the Remote URL `https://mcp.cresa.one/mcp`. Check the client name and callback with the user before granting access. Confirm `show_site`, `ShowContent` and `manage_files` appear in a fresh chat.

**Perplexity** manages uploaded skills and remote connectors separately. If a selected plugin is unavailable, check the installed list and remove its selection from the chat. Reuse a working connector. If missing, use **Add MCP connector** with `https://mcp.cresa.one/mcp`. Select the connected entry in a new thread and confirm `show_site` is available.

For either client, verify read-only access with `show_site` for a user-specified Site, or list recent Sites with `show_site({})` if account access was requested. Report skills, authorization, successful tool calls and visible cards separately. If a host returns JSON without a card, summarize it in text. Never publish, upload or change permissions as a connection test.

Maintainers can prepare the skills package with `python3 scripts/sync-skill.py --perplexity-zip /tmp/cresa-one-perplexity.zip`. Use a new output path. The upload contains the skills and setup guide. Adding it does not sign in the remote connector.

### First-run check

From a checkout of this repo, install the local package, start a new chat, and ask: "Walk me through a first Site: publish it, then update the same link."

Before any live call, the agent should say what the connection can read, change, and send. Sign-in is the emailed cresa.one code. The plugin asks for read and write. The consent page lets you grant read-only instead, and a later change asks you to allow writes. The run should publish one Site, update that same URL, ask whether to remember this preference, and end on the link.

- Claude Code: `/plugin marketplace add ./skill`, then `/plugin install cresa-one@cresa-one`. Sign in with `/mcp`.
- Codex: `codex plugin marketplace add ./skill`, then `codex plugin add cresa-one@cresa-one`. The `setup` skill is the onboarding skill. Start a new task after installing.
- Cursor: copy `plugins/cresa-one` to `~/.cursor/plugins/local/cresa-one`, reload, and install it from Customize.

The Open / Update / Copy buttons on the Site card ship in the MCP Worker at `https://mcp.cresa.one/mcp`, not in this package. Hosts without MCP Apps follow the setup skill's text steps instead. This repository does not deploy the Worker.

## Links

[Product documentation](https://cresa.one/docs) · [API reference](https://cresa.one/openapi.json) · [Source and issues](https://github.com/cresadotone/skill)

License: MIT.

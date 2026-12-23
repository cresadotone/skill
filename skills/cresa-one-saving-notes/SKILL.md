---
name: cresa-one-saving-notes
description: >-
  Save Markdown notes in the account's private default Drive so any signed-in
  agent can pick them up later. Use when asked to save a note, update a note,
  find notes, or delete a note. Do not use notes for repository code.
---

# Save notes

## Runtime

This skill shares one runtime with the core `cresa-one` skill: `../cresa-one/` relative to this skill's directory (Claude Code: `${CLAUDE_SKILL_DIR}/../cresa-one`). Below, `{core}` means that directory's absolute path. Do not copy helpers elsewhere.

This is the standalone copy, not the plugin. If `{core}` does not exist, install the core skill with `npx skills add cresadotone/skill --skill cresa-one`, adding `-g` when this skill is installed globally. Nothing here configures the MCP server: when a step needs it and the client does not list it, have the user add `https://mcp.cresa.one/mcp` first (Claude Code: `claude mcp add --transport http cresa-one https://mcp.cresa.one/mcp`, then `/mcp`).

- Run helpers with `bash`, for example `bash {core}/scripts/publish.sh --help`. On Windows use Git Bash; from PowerShell: `& "$env:ProgramFiles\Git\bin\bash.exe" {core}/scripts/publish.sh --help`.
- Offline preparation, help and `--dry-run` skip sign-in, version checks, setup and uploads. Use locally installed dependencies or a supplied share card. Stop after checking the requested files.
- For remote tools, connect `https://mcp.cresa.one/mcp` using the client's OAuth store. Explain permissions before sign-in. Sign-in alone never authorizes publication. If the user only asked to connect, stop after verifying the connection.
- Direct REST and local helpers use separate credentials. For account operations use `$CRESAONE_API_KEY` or `~/.cresaone/credentials`. Load credentials only for a requested live operation. Never print or request secrets in chat.
- On MCP versions before 0.5.0 or when the version is unknown, use the local publishing helpers for file transfers and edits. Always verify the saved file or live page. An upload URL alone proves no transfer. If the API omits `notifications.queued`, report invite delivery unverified even when `sent` lists recipients.
- Rules for version checks, reporting, and anything this page does not cover live in `{core}/SKILL.md`. Current product docs: https://cresa.one/docs. If docs and live API behavior disagree, trust the live API.

Notes are private files under `notes/` on the default Drive. Read by `noteId` for an exact match. Keep both the ID and latest revision for later edits.

- `SaveNote` writes a Markdown note and returns `noteId` plus a `revision`.
- `UpdateNote` needs that `noteId` and `expectedRevision`. It pauses for approval.
- `GetNotes` lists notes. Pass `noteId` before changing one you have only seen as a snippet.
- `DeleteNote` needs the same `noteId` and `expectedRevision`, and pauses for approval.

Do not put repository code in notes. Use a Drive folder for project files, or a Site when the person wants a public URL.

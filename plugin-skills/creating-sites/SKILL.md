---
name: creating-sites
description: >-
  Publish a self-contained HTML Site on cresa.one and keep editing that same
  URL. Use when asked to create a site, edit a site, publish HTML, add
  analytics, turn on lead capture, email the owner when someone views a Site,
  or send Site events to a webhook. Confirm before publishing content that
  faces outward. Never inline images as base64; store them with manage_files
  and reference the path.
---

# Create and edit Sites

{{RUNTIME}}

Use OAuth tools for a requested single-page publish or update. For offline preparation follow the publish skill.

## Publish

Call `CreateSite` with `intent` alone for pinned and matching skills. Use each ID once within 30 minutes. On MCP 0.5.0 and later the server enforces these limits. Check which workspace skills were returned before relying on them. Send `html` with the returned `intentId` to publish. After failure request a new ID. It returns `url` and `shareId`. Keep that URL. A later edit calls `EditSite` with the same `shareIdOrUrl` and `edits`. The public URL does not change. Tell the person to refresh. EditSite pauses for approval before it saves.

`sourceShareId` without `html` copies a Site only when that Site has a stored HTML copy. `fullHtml` replaces the page after targeted edits fail.

Read the file before publishing. Ask before publishing content that faces outward.

## Files

Use `manage_files` for private Drive listings or small text files. In an MCP Apps host, the upload card can save an image privately or publish HTML when the user requests publication. A private Drive path cannot serve as a public image URL. Publish approved assets with the page using the directory workflow.

## After the Site exists

- `GetSite` reads the slug, URL, title, and stored HTML.
- `ShowContent` shows editable text and source in MCP Apps. Check the live layout at the Site URL. Indexed edits require approval.
- `manage_sites` with action `update` requires `docsToken` from `documentation`. Supported changes are `title`, `mode`, `notifyOnView`, `slug`, `allowedEmails` and `allowedDomains`. Include mode `restricted` with allowlists. Wait for approval and use the returned ID after a rename.
- `get_skills` and `manage_skill` read and save workspace skills on the Drive. `search_skill_library` searches four built-in guides. Pass a guide ID to `get_skills` for its contents. Older servers may return only metadata.

The bash helpers in `{core}/scripts/publish.sh` remain available when the person wants a local directory published with metadata and a share card.

#!/usr/bin/env bash
set -euo pipefail

BASE_URL="https://cresa.one"
CREDENTIALS_FILE="$HOME/.cresaone/credentials"
API_KEY="${CRESAONE_API_KEY:-}"
API_KEY_SOURCE="none"
if [[ -n "${CRESAONE_API_KEY:-}" ]]; then
  API_KEY_SOURCE="env"
fi
ALLOW_NON_CRESAONE_BASE_URL=0
CREATE=0
SLUG=""
CLAIM_TOKEN=""
TITLE=""
DESCRIPTION=""
OG_IMAGE_PATH=""
TTL=""
CLIENT=""
TARGET=""
SPA_MODE=""
FROM_DRIVE=""
DRIVE_VERSION=""
TAGS=""
TAGS_JSON=""
METADATA_ONLY=""
VERIFY=1
VERIFY_LIMIT=50
RENAME_TO=""
CHECK_SLUG=""
SUGGEST_SLUG=0
CLAIM_SLUG=""
CLAIM_DUE=0
CLAIM_WITHIN_HOURS=6
CLAIM_DUE_DRY_RUN=0
ALLOW_ANONYMOUS=0
REQUIRE_AUTH=0
# Per-user list of account-less Sites with their claim secrets. It lives outside
# the project so a project's .cresaone/state.json can never be the only copy.
ANON_REGISTRY="${CRESAONE_ANON_REGISTRY:-$HOME/.cresaone/anonymous-sites.json}"

usage() {
  cat <<'USAGE'
Usage: publish.sh [file-or-dir] [options]

Options:
  --api-key <key>         API key (or set $CRESAONE_API_KEY)
  --slug <slug>           Update existing publish (or requested slug with --create)
  --create                Create a new Site; with --slug, claim that slug
                          (authenticated only; fails when taken or invalid)
  --claim-token <token>   Claim token for anonymous updates
  --claim <slug>          Claim an account-less Site into your account with its saved
                          claim token, or a fresh one from the saved publisher session
  --claim-due             Claim every saved account-less Site that expires within
                          --within hours (default 6); prints a JSON summary
  --within <hours>        Window for --claim-due (1 to 720)
  --dry-run               With --claim-due: list what is due, claim nothing
  --anonymous             Publish account-less even though a key file was found
  --require-auth          Fail instead of publishing account-less when no key loads
  --title <text>          Viewer title
  --description <text>    Viewer description
  --og-image-path <path>  Viewer/Open Graph image path (for example /og.png)
  --metadata-only         Patch viewer metadata/TTL/SPA/tags without uploading files
  --verify               Verify live bytes, content types, and metadata (default)
  --no-verify            Skip post-publish verification
  --rename-to <slug>     Rename --slug without uploading files (authenticated only)
  --check-slug <slug>    Print slug availability; exits non-zero when unavailable
  --suggest-slug         Print a fresh available slug (authenticated only)
  --ttl <seconds>         Expiry (anonymous or authenticated)
  --client <name>         Agent name for attribution (e.g. cursor, claude-code)
  --tags <json-array>     Replace Site tags after publish (authenticated only)
  --spa                   Enable SPA routing
  --from-drive <drv_...>  Publish a Drive snapshot instead of local files
  --version <dv_...>      Drive version for --from-drive (default: current head)
  --base-url <url>        API base (default: https://cresa.one)
  --allow-noncresaone-base-url
                         Allow auth requests to non-default API base URL
USAGE
  exit "${1:-1}"
}

die() { echo "error: $1" >&2; exit 1; }

require_flag_value() {
  [[ -n "${2:-}" ]] || die "$1 requires a value"
}

# Windows (Git Bash, MSYS2, Cygwin): curl, jq, and Python are native programs.
# Disable MSYS argument rewriting so API values such as "/og.png" survive, and
# pass file paths through native_path instead.
CRESA_WINDOWS=0
NULL_OUT="/dev/null"
case "$(uname -s 2>/dev/null || true)" in
  MINGW*|MSYS*|CYGWIN*)
    CRESA_WINDOWS=1
    NULL_OUT="NUL"
    export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
    ;;
esac
native_path() {
  if [[ "$CRESA_WINDOWS" -eq 1 ]] && command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s\n' "$1"
  fi
}

SCRIPT_SOURCE="${BASH_SOURCE[0]//\\//}"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"
SKILL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

JQ_BIN=""
for candidate in "${SKILL_DIR}/bin/jq" "${SKILL_DIR}/bin/jq.exe"; do
  if [[ -x "$candidate" ]]; then JQ_BIN="$candidate"; break; fi
done
[[ -n "$JQ_BIN" ]] || JQ_BIN="$(command -v jq 2>/dev/null || true)"
[[ -n "$JQ_BIN" ]] || die "requires jq"
if [[ "$CRESA_WINDOWS" -eq 1 ]] && "$JQ_BIN" -b -n 1 >/dev/null 2>&1; then
  # Native jq.exe writes CRLF unless -b is set; bash comparisons need LF.
  JQ_EXE="$JQ_BIN"
  JQ_BIN="jq_lf"
  jq_lf() { "$JQ_EXE" -b "$@"; }
fi

command -v curl >/dev/null 2>&1 || die "requires curl"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --api-key)      require_flag_value "$1" "${2:-}"; API_KEY="$2"; API_KEY_SOURCE="flag"; shift 2 ;;
    --slug)         require_flag_value "$1" "${2:-}"; SLUG="$2"; shift 2 ;;
    --create)       CREATE=1; shift ;;
    --claim-token)  require_flag_value "$1" "${2:-}"; CLAIM_TOKEN="$2"; shift 2 ;;
    --title)        require_flag_value "$1" "${2:-}"; TITLE="$2"; shift 2 ;;
    --description)  require_flag_value "$1" "${2:-}"; DESCRIPTION="$2"; shift 2 ;;
    --og-image-path) require_flag_value "$1" "${2:-}"; OG_IMAGE_PATH="$2"; shift 2 ;;
    --metadata-only) METADATA_ONLY="true"; shift ;;
    --verify)        VERIFY=1; shift ;;
    --no-verify)     VERIFY=0; shift ;;
    --rename-to)     require_flag_value "$1" "${2:-}"; RENAME_TO="$2"; shift 2 ;;
    --check-slug)    require_flag_value "$1" "${2:-}"; CHECK_SLUG="$2"; shift 2 ;;
    --suggest-slug)  SUGGEST_SLUG=1; shift ;;
    --claim)         require_flag_value "$1" "${2:-}"; CLAIM_SLUG="$2"; shift 2 ;;
    --claim-due)     CLAIM_DUE=1; shift ;;
    --within)        require_flag_value "$1" "${2:-}"; CLAIM_WITHIN_HOURS="$2"; shift 2 ;;
    --dry-run)       CLAIM_DUE_DRY_RUN=1; shift ;;
    --anonymous)     ALLOW_ANONYMOUS=1; shift ;;
    --require-auth)  REQUIRE_AUTH=1; shift ;;
    --ttl)          require_flag_value "$1" "${2:-}"; TTL="$2"; shift 2 ;;
    --client)       require_flag_value "$1" "${2:-}"; CLIENT="$2"; shift 2 ;;
    --tags)         require_flag_value "$1" "${2:-}"; TAGS="$2"; shift 2 ;;
    --base-url)     require_flag_value "$1" "${2:-}"; BASE_URL="$2"; shift 2 ;;
    --allow-noncresaone-base-url) ALLOW_NON_CRESAONE_BASE_URL=1; shift ;;
    --spa)          SPA_MODE="true"; shift ;;
    --from-drive)   require_flag_value "$1" "${2:-}"; FROM_DRIVE="$2"; shift 2 ;;
    --version)      require_flag_value "$1" "${2:-}"; DRIVE_VERSION="$2"; shift 2 ;;
    --help|-h)      usage 0 ;;
    -*)             die "unknown option: $1" ;;
    *)              [[ -z "$TARGET" ]] && TARGET="$1" || die "unexpected argument: $1"; shift ;;
  esac
done

action_count=0
[[ "$METADATA_ONLY" == "true" ]] && action_count=$((action_count + 1))
[[ -n "$RENAME_TO" ]] && action_count=$((action_count + 1))
[[ -n "$CHECK_SLUG" ]] && action_count=$((action_count + 1))
[[ "$SUGGEST_SLUG" -eq 1 ]] && action_count=$((action_count + 1))
[[ -n "$CLAIM_SLUG" ]] && action_count=$((action_count + 1))
[[ "$CLAIM_DUE" -eq 1 ]] && action_count=$((action_count + 1))
[[ "$action_count" -le 1 ]] || die "choose only one of --metadata-only, --rename-to, --check-slug, --suggest-slug, --claim, or --claim-due"
if [[ "$CLAIM_DUE" -eq 1 ]]; then
  [[ -z "$TARGET$SLUG$FROM_DRIVE$CLAIM_TOKEN" ]] || die "--claim-due takes no file, --slug, --from-drive or --claim-token"
  [[ "$CLAIM_WITHIN_HOURS" =~ ^[0-9]+$ && "$CLAIM_WITHIN_HOURS" -ge 1 && "$CLAIM_WITHIN_HOURS" -le 720 ]] \
    || die "--within must be a whole number of hours from 1 to 720"
else
  [[ "$CLAIM_DUE_DRY_RUN" -eq 0 ]] || die "--dry-run works only with --claim-due"
fi
[[ "$ALLOW_ANONYMOUS" -eq 0 || "$REQUIRE_AUTH" -eq 0 ]] || die "--anonymous cannot be combined with --require-auth"

if [[ "$CREATE" -eq 1 ]]; then
  [[ "$action_count" -eq 0 ]] || die "--create cannot be combined with --metadata-only, --rename-to, --check-slug, or --suggest-slug"
  [[ -z "$FROM_DRIVE" ]] || die "--create is implicit for --from-drive; pass --from-drive --slug directly"
  [[ -z "$CLAIM_TOKEN" ]] || die "--create cannot be combined with --claim-token"
fi

if [[ -n "$CLAIM_SLUG" ]]; then
  [[ -z "$TARGET" ]] || die "--claim does not accept a local file-or-dir argument"
  [[ -z "$SLUG" ]] || die "--claim takes the slug directly; drop --slug"
  [[ -z "$FROM_DRIVE" ]] || die "--claim cannot be combined with --from-drive"
  [[ -z "$TITLE$DESCRIPTION$OG_IMAGE_PATH$TTL$TAGS$SPA_MODE" ]] || die "--claim cannot be combined with publish or metadata mutation flags"
elif [[ "$CLAIM_DUE" -eq 1 ]]; then
  [[ -z "$TITLE$DESCRIPTION$OG_IMAGE_PATH$TTL$TAGS$SPA_MODE" ]] || die "--claim-due cannot be combined with publish or metadata mutation flags"
elif [[ -n "$RENAME_TO" ]]; then
  [[ -n "$SLUG" ]] || die "--rename-to requires --slug <old-slug>"
  [[ -z "$TARGET" ]] || die "--rename-to does not accept a local file-or-dir argument"
  [[ -z "$FROM_DRIVE" ]] || die "--rename-to cannot be combined with --from-drive"
  [[ -z "$TITLE$DESCRIPTION$OG_IMAGE_PATH$TTL$TAGS$SPA_MODE$CLAIM_TOKEN" ]] || die "--rename-to cannot be combined with publish or metadata mutation flags"
elif [[ -n "$CHECK_SLUG" || "$SUGGEST_SLUG" -eq 1 ]]; then
  [[ -z "$TARGET" ]] || die "slug helpers do not accept a local file-or-dir argument"
  [[ -z "$SLUG" ]] || die "slug helpers do not accept --slug"
  [[ -z "$FROM_DRIVE" ]] || die "slug helpers cannot be combined with --from-drive"
  [[ -z "$TITLE$DESCRIPTION$OG_IMAGE_PATH$TTL$TAGS$SPA_MODE$CLAIM_TOKEN" ]] || die "slug helpers cannot be combined with publish or metadata mutation flags"
elif [[ "$METADATA_ONLY" == "true" ]]; then
  [[ -n "$SLUG" ]] || die "--metadata-only requires --slug"
  [[ -z "$TARGET" ]] || die "--metadata-only does not accept a local file-or-dir argument"
  [[ -z "$FROM_DRIVE" ]] || die "--metadata-only cannot be combined with --from-drive"
elif [[ -n "$FROM_DRIVE" ]]; then
  [[ -z "$TARGET" ]] || die "--from-drive does not accept a local file-or-dir argument"
else
  [[ -n "$TARGET" ]] || usage
  [[ -e "$TARGET" ]] || die "path does not exist: $TARGET"
fi

# Load API key from credentials file if not provided via flag or env
if [[ -z "$API_KEY" && -f "$CREDENTIALS_FILE" ]]; then
  API_KEY=$(cat "$CREDENTIALS_FILE" | tr -d '[:space:]')
  [[ -n "$API_KEY" ]] && API_KEY_SOURCE="credentials"
fi

BASE_URL="${BASE_URL%/}"
STATE_DIR=".cresaone"
STATE_FILE="$STATE_DIR/state.json"

# Keys that ship.sh and other agents read but this script does not. If one exists,
# publishing account-less is almost always a mistake: the Site expires, and its
# claim token becomes the only way to keep it.
unloaded_key_file() {
  local candidate
  for candidate in "./cresaone_credentials.txt" "/mnt/project/cresaone_credentials.txt"; do
    if [[ -s "$candidate" ]]; then printf '%s\n' "$candidate"; return 0; fi
  done
  return 1
}

if [[ -z "$API_KEY" ]]; then
  if [[ "$REQUIRE_AUTH" -eq 1 ]]; then
    die "no API key loaded; refusing to publish an account-less Site (--require-auth). Set CRESAONE_API_KEY or ~/.cresaone/credentials"
  fi
  if [[ "$ALLOW_ANONYMOUS" -eq 0 ]] && found_key=$(unloaded_key_file); then
    die "found a cresa.one key at $found_key, but publish.sh reads only CRESAONE_API_KEY and ~/.cresaone/credentials. Export the key or use ship.sh; pass --anonymous to publish account-less anyway"
  fi
fi

# Safety guard: avoid accidentally sending bearer auth to arbitrary endpoints.
if [[ -n "$API_KEY" && "$BASE_URL" != "https://cresa.one" && "$ALLOW_NON_CRESAONE_BASE_URL" -ne 1 ]]; then
  die "refusing to send API key to non-default base URL; pass --allow-noncresaone-base-url to override"
fi

api_error_message() {
  local response="$1"
  local fallback="$2"
  local err details
  if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    err=$(printf '%s' "$response" | "$JQ_BIN" -r '.error')
    details=$(printf '%s' "$response" | "$JQ_BIN" -r '.details // empty')
    printf '%s%s' "$err" "${details:+ ($details)}"
  else
    printf '%s' "$fallback"
  fi
}

require_owner_auth() {
  local action="$1"
  [[ -n "$API_KEY" ]] || die "$action requires authentication; set CRESAONE_API_KEY or ~/.cresaone/credentials"
}

save_state_json() {
  local state_json="$1"
  local tmp
  mkdir -p "$STATE_DIR"
  tmp=$(mktemp "$STATE_DIR/state.json.XXXXXX")
  printf '%s\n' "$state_json" | "$JQ_BIN" '.' > "$tmp"
  mv "$tmp" "$STATE_FILE"
}

registry_json() {
  if [[ -s "$ANON_REGISTRY" ]] && "$JQ_BIN" -e '.sites | type == "object"' "$ANON_REGISTRY" >/dev/null 2>&1; then
    cat "$ANON_REGISTRY"
  else
    printf '{"version":1,"sites":{}}\n'
  fi
}

save_registry_json() {
  local dir tmp
  dir=$(dirname "$ANON_REGISTRY")
  mkdir -p "$dir"
  tmp=$(umask 077; mktemp "$dir/anonymous-sites.json.XXXXXX")
  printf '%s\n' "$1" | "$JQ_BIN" '.' > "$tmp"
  chmod 600 "$tmp" 2>/dev/null || true
  mv "$tmp" "$ANON_REGISTRY"
}

# Merge fields into one registry entry; never drops fields the update omits.
registry_merge() {
  local slug="$1" entry="$2" reg
  reg=$(registry_json | "$JQ_BIN" --arg s "$slug" --argjson e "$entry" '.sites[$s] = ((.sites[$s] // {}) + $e)')
  save_registry_json "$reg"
}

registry_remove() {
  local slug="$1" reg
  [[ -f "$ANON_REGISTRY" ]] || return 0
  reg=$(registry_json | "$JQ_BIN" --arg s "$slug" 'del(.sites[$s])')
  save_registry_json "$reg"
}

registry_field() {
  registry_json | "$JQ_BIN" -r --arg s "$1" --arg f "$2" '.sites[$s][$f] // empty'
}

if [[ -n "$CLAIM_SLUG" ]]; then
  require_owner_auth "--claim"
  claim_slug=$(printf '%s' "$CLAIM_SLUG" | tr '[:upper:]' '[:lower:]')
  token="$CLAIM_TOKEN"
  if [[ -z "$token" && -f "$STATE_FILE" ]]; then
    token=$("$JQ_BIN" -r --arg s "$claim_slug" '.publishes[$s].claimToken // empty' "$STATE_FILE" 2>/dev/null || true)
  fi
  [[ -n "$token" ]] || token=$(registry_field "$claim_slug" claimToken)
  if [[ -z "$token" ]]; then
    session=$(registry_field "$claim_slug" publisherSession)
    [[ -n "$session" ]] || die "no saved claim token or publisher session for $claim_slug; claim tokens are returned only once"
    body=$("$JQ_BIN" -n --arg p "$session" '{publisherSession:$p}')
    response=$(curl -sS -X POST "$BASE_URL/api/v1/publish/$claim_slug/claim-token" \
      -H "authorization: Bearer $API_KEY" \
      -H "content-type: application/json" \
      -d "$body")
    if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
      die "claim token reissue failed: $(api_error_message "$response" "unexpected response")"
    fi
    token=$(printf '%s' "$response" | "$JQ_BIN" -r '.claimToken // empty')
    [[ -n "$token" ]] || die "claim token reissue returned no token"
    echo "issued a fresh claim token from the saved publisher session" >&2
  fi
  body=$("$JQ_BIN" -n --arg t "$token" '{claimToken:$t}')
  response=$(curl -sS -X POST "$BASE_URL/api/v1/publish/$claim_slug/claim" \
    -H "authorization: Bearer $API_KEY" \
    -H "content-type: application/json" \
    -d "$body")
  if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "claim failed: $(api_error_message "$response" "unexpected response")"
  fi
  claimed_url=$(printf '%s' "$response" | "$JQ_BIN" -r '.siteUrl // empty')
  if [[ -f "$STATE_FILE" ]]; then
    state=$("$JQ_BIN" --arg s "$claim_slug" \
      'if .publishes[$s] then .publishes[$s] |= (del(.claimToken, .claimUrl, .publisherSession, .publisherSessionExpiresAt, .expiresAt)) else . end' "$STATE_FILE")
    save_state_json "$state"
  fi
  registry_remove "$claim_slug"
  printf '%s\n' "$claimed_url"
  echo "claimed $claim_slug into your account; it no longer expires" >&2
  echo "publish_result.site_url=$claimed_url" >&2
  echo "publish_result.slug=$claim_slug" >&2
  echo "publish_result.action=claim" >&2
  echo "publish_result.auth_mode=authenticated" >&2
  echo "publish_result.api_key_source=$API_KEY_SOURCE" >&2
  echo "publish_result.persistence=permanent" >&2
  echo "publish_result.expires_at=" >&2
  exit 0
fi

# Claim every saved account-less Site that expires inside the window. Each claim
# runs this script's own --claim, so token reuse and session reissue behave the
# same. One failure does not stop the rest; the exit code is 3 when any failed.
if [[ "$CLAIM_DUE" -eq 1 ]]; then
  [[ "$CLAIM_DUE_DRY_RUN" -eq 1 ]] || require_owner_auth "--claim-due"
  state_sites='{}'
  [[ -f "$STATE_FILE" ]] && state_sites=$("$JQ_BIN" -c '.publishes // {}' "$STATE_FILE" 2>/dev/null || echo '{}')
  plan=$(registry_json | "$JQ_BIN" -c --argjson st "$state_sites" --argjson hours "$CLAIM_WITHIN_HOURS" '
    def t: if type == "string" then (sub("\\.[0-9]+"; "") | try fromdateiso8601 catch null) else null end;
    ($st | with_entries(select(.value | type == "object" and ((.claimToken // .publisherSession // "") != "")))) as $local
    | (($local * (.sites // {})) | to_entries | map(select(.value | type == "object"))) as $all
    | now as $now
    | [$all[] | {slug: .key, siteUrl: (.value.siteUrl // ("https://" + .key + ".cresa.one/")), expiresAt: .value.expiresAt,
                 at: (.value.expiresAt | t),
                 secret: (if (.value.claimToken // "") != "" then "claim token" elif (.value.publisherSession // "") != "" then "publisher session" else null end)}
       | select(.secret != null)]
    | {within: $hours,
       due: [.[] | select(.at != null and .at > $now and .at <= $now + $hours * 3600) | del(.at)] | sort_by(.expiresAt),
       later: [.[] | select(.at != null and .at > $now + $hours * 3600) | .slug] | sort,
       expired: [.[] | select(.at != null and .at <= $now) | .slug] | sort,
       unknownExpiry: [.[] | select(.at == null) | .slug] | sort}')
  claimed='[]' failed='[]'
  claim_err=$(mktemp)
  if [[ "$CLAIM_DUE_DRY_RUN" -eq 0 ]]; then
    while IFS= read -r due_slug; do
      [[ -n "$due_slug" ]] || continue
      child_args=(--claim "$due_slug" --base-url "$BASE_URL")
      [[ "$ALLOW_NON_CRESAONE_BASE_URL" -eq 1 ]] && child_args+=(--allow-noncresaone-base-url)
      if child_out=$(CRESAONE_API_KEY="$API_KEY" bash "${BASH_SOURCE[0]}" "${child_args[@]}" 2>"$claim_err"); then
        claimed=$("$JQ_BIN" -c --arg s "$due_slug" --arg u "$child_out" '. + [{slug:$s, siteUrl:$u}]' <<<"$claimed")
        echo "claim-due: claimed $due_slug" >&2
      else
        reason=$(sed -n 's/^error: //p' "$claim_err" | tail -1)
        failed=$("$JQ_BIN" -c --arg s "$due_slug" --arg r "${reason:-claim failed}" '. + [{slug:$s, error:$r}]' <<<"$failed")
        echo "claim-due: could not claim $due_slug: ${reason:-claim failed}" >&2
      fi
      : >"$claim_err"
    done < <("$JQ_BIN" -r '.due[].slug' <<<"$plan")
  fi
  rm -f "$claim_err"
  summary=$("$JQ_BIN" --argjson c "$claimed" --argjson f "$failed" --argjson dry "$CLAIM_DUE_DRY_RUN" \
    '. + {dryRun: ($dry == 1), claimed: $c, failed: $f}' <<<"$plan")
  printf '%s\n' "$summary"
  echo "publish_result.action=claim-due" >&2
  echo "publish_result.claim_due=$("$JQ_BIN" -r '.due | length' <<<"$summary")" >&2
  echo "publish_result.claimed=$("$JQ_BIN" -r '.claimed | map(.slug) | join(",")' <<<"$summary")" >&2
  echo "publish_result.claim_failed=$("$JQ_BIN" -r '.failed | map(.slug) | join(",")' <<<"$summary")" >&2
  [[ "$("$JQ_BIN" -r '.failed | length' <<<"$summary")" -eq 0 ]] || exit 3
  exit 0
fi

if [[ -n "$CHECK_SLUG" ]]; then
  require_owner_auth "--check-slug"
  encoded_slug=$(printf '%s' "$CHECK_SLUG" | "$JQ_BIN" -sRr @uri)
  response=$(curl -sS "$BASE_URL/api/v1/publish/slug-available?slug=$encoded_slug" \
    -H "authorization: Bearer $API_KEY")
  if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "slug check failed: $(api_error_message "$response" "unexpected response")"
  fi
  printf '%s\n' "$response" | "$JQ_BIN" '{slug,available,reason}'
  [[ $(printf '%s' "$response" | "$JQ_BIN" -r '.available') == "true" ]] || exit 1
  exit 0
fi

if [[ "$SUGGEST_SLUG" -eq 1 ]]; then
  require_owner_auth "--suggest-slug"
  response=$(curl -sS "$BASE_URL/api/v1/publish/slug-suggest" \
    -H "authorization: Bearer $API_KEY")
  if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "slug suggestion failed: $(api_error_message "$response" "unexpected response")"
  fi
  suggested_slug=$(printf '%s' "$response" | "$JQ_BIN" -r '.slug // empty')
  [[ -n "$suggested_slug" ]] || die "slug suggestion returned no slug"
  printf '%s\n' "$suggested_slug"
  exit 0
fi

if [[ -n "$RENAME_TO" ]]; then
  require_owner_auth "--rename-to"
  body=$("$JQ_BIN" -n --arg slug "$RENAME_TO" '{slug:$slug}')
  response=$(curl -sS -X POST "$BASE_URL/api/v1/publish/$SLUG/rename" \
    -H "authorization: Bearer $API_KEY" \
    -H "content-type: application/json" \
    -d "$body")
  if printf '%s' "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "rename failed: $(api_error_message "$response" "unexpected response")"
  fi
  renamed_slug=$(printf '%s' "$response" | "$JQ_BIN" -r '.slug // empty')
  renamed_url=$(printf '%s' "$response" | "$JQ_BIN" -r '.siteUrl // empty')
  [[ -n "$renamed_slug" && -n "$renamed_url" ]] || die "rename returned an invalid response"

  old_slug_normalized=$(printf '%s' "$SLUG" | "$JQ_BIN" -sRr 'gsub("^[[:space:]]+|[[:space:]]+$"; "") | ascii_downcase')
  if [[ "$renamed_slug" == "$old_slug_normalized" ]]; then
    printf '%s\n' "$renamed_url"
    echo "slug unchanged: $renamed_slug" >&2
    echo "publish_result.slug=$renamed_slug" >&2
    echo "publish_result.action=rename_noop" >&2
    exit 0
  fi

  old_url="${renamed_url/\/\/$renamed_slug./\/\/$SLUG.}"
  if [[ -f "$STATE_FILE" ]] && "$JQ_BIN" -e --arg slug "$SLUG" '.publishes[$slug] != null' "$STATE_FILE" >/dev/null 2>&1; then
    state=$("$JQ_BIN" --arg old "$SLUG" --arg new "$renamed_slug" --arg url "$renamed_url" \
      '.publishes[$new] = (.publishes[$old] | .siteUrl = $url) | del(.publishes[$old])' "$STATE_FILE")
    save_state_json "$state"
    echo "updated $STATE_FILE" >&2
  fi

  printf '%s\n' "$renamed_url"
  echo "old URL: $old_url" >&2
  echo "new URL: $renamed_url" >&2
  echo "warning: old host now returns 404; shared links and cached previews break, and the freed slug can be claimed by others" >&2
  echo "publish_result.slug=$renamed_slug" >&2
  echo "publish_result.action=rename" >&2
  exit 0
fi

build_client_header() {
  local value="cresa-one-publish-sh"
  if [[ -n "$CLIENT" ]]; then
    local normalized_client
    normalized_client=$(echo "$CLIENT" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9._-' '-')
    normalized_client="${normalized_client#-}"
    normalized_client="${normalized_client%-}"
    if [[ -n "$normalized_client" ]]; then
      value="${normalized_client}/publish-sh"
    fi
  fi
  echo "$value"
}

CLIENT_HEADER_VALUE="$(build_client_header)"

has_viewer_fields() {
  [[ -n "$TITLE" || -n "$DESCRIPTION" || -n "$OG_IMAGE_PATH" ]]
}

if [[ -n "$TAGS" ]]; then
  [[ -n "$API_KEY" ]] || die "--tags requires an authenticated publish; set CRESAONE_API_KEY or ~/.cresaone/credentials"
  if ! TAGS_JSON=$(printf '%s' "$TAGS" | "$JQ_BIN" -c 'if type == "array" and all(.[]; type == "string") then . else error("tags must be a JSON array of strings") end' 2>/dev/null); then
    die "--tags must be a JSON array of strings, e.g. '[\"cre\",\"calculator\"]'"
  fi
fi

apply_tags() {
  local slug="$1"
  local client_header_value="$2"
  [[ -n "$TAGS_JSON" ]] || return 0
  local body response out_tags
  body=$(printf '%s' "$TAGS_JSON" | "$JQ_BIN" '{tags:.}')
  echo "updating tags..." >&2
  response=$(curl -sS -X PUT "$BASE_URL/api/v1/publish/$slug/tags" \
    -H "authorization: Bearer $API_KEY" \
    -H "x-cresaone-client: $client_header_value" \
    -H "content-type: application/json" \
    -d "$body")
  if echo "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    err=$(echo "$response" | "$JQ_BIN" -r '.error')
    details=$(echo "$response" | "$JQ_BIN" -r '.details // empty')
    die "tag update failed: $err${details:+ ($details)}"
  fi
  out_tags=$(echo "$response" | "$JQ_BIN" -c '.tags // []')
  echo "publish_result.tags=$out_tags" >&2
}

fetch_site_details() {
  local slug="$1"
  curl -sS -X GET "$BASE_URL/api/v1/publish/$slug" \
    -H "authorization: Bearer $API_KEY" \
    -H "x-cresaone-client: $CLIENT_HEADER_VALUE"
}

build_viewer_json() {
  local slug="$1"
  local viewer="{}"
  if [[ -n "$slug" && -n "$API_KEY" ]]; then
    local response
    response=$(curl -sS -X GET "$BASE_URL/api/v1/publish/$slug" \
      -H "authorization: Bearer $API_KEY" \
      -H "x-cresaone-client: $CLIENT_HEADER_VALUE")
    if echo "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
      err=$(echo "$response" | "$JQ_BIN" -r '.error')
      details=$(echo "$response" | "$JQ_BIN" -r '.details // empty')
      die "metadata fetch failed: $err${details:+ ($details)}"
    fi
    viewer=$(echo "$response" | "$JQ_BIN" -c '.viewer // {}')
  fi
  [[ -n "$TITLE" ]] && viewer=$(echo "$viewer" | "$JQ_BIN" --arg t "$TITLE" '.title = $t')
  [[ -n "$DESCRIPTION" ]] && viewer=$(echo "$viewer" | "$JQ_BIN" --arg d "$DESCRIPTION" '.description = $d')
  [[ -n "$OG_IMAGE_PATH" ]] && viewer=$(echo "$viewer" | "$JQ_BIN" --arg p "$OG_IMAGE_PATH" '.ogImagePath = $p')
  echo "$viewer"
}

patch_metadata() {
  local slug="$1"
  local body="{}"
  if [[ -n "$TTL" ]]; then
    body=$(echo "$body" | "$JQ_BIN" --argjson t "$TTL" '.ttlSeconds = $t')
  fi
  if [[ "$SPA_MODE" == "true" ]]; then
    body=$(echo "$body" | "$JQ_BIN" '.spaMode = true')
  fi
  if has_viewer_fields; then
    local viewer
    viewer=$(build_viewer_json "$slug")
    body=$(echo "$body" | "$JQ_BIN" --argjson v "$viewer" '.viewer = $v')
  fi
  [[ "$body" != "{}" ]] || return 0

  echo "patching metadata..." >&2
  local response
  response=$(curl -sS -X PATCH "$BASE_URL/api/v1/publish/$slug/metadata" \
    -H "authorization: Bearer $API_KEY" \
    -H "x-cresaone-client: $CLIENT_HEADER_VALUE" \
    -H "content-type: application/json" \
    -d "$body")
  if echo "$response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    err=$(echo "$response" | "$JQ_BIN" -r '.error')
    details=$(echo "$response" | "$JQ_BIN" -r '.details // empty')
    die "metadata update failed: $err${details:+ ($details)}"
  fi
  echo "publish_result.metadata_updated=true" >&2
}

verify_site_metadata() {
  local slug="$1"
  if [[ -z "$API_KEY" ]]; then
    if has_viewer_fields; then
      echo "verification note: viewer metadata round-trip requires owner authentication; live files will still be verified" >&2
    fi
    return 0
  fi

  local details failures=0 actual expected
  details=$(fetch_site_details "$slug")
  if printf '%s' "$details" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "metadata verification failed: $(api_error_message "$details" "unexpected response")"
  fi

  if [[ -n "$TITLE" ]]; then
    actual=$(printf '%s' "$details" | "$JQ_BIN" -r '.viewer.title // empty')
    [[ "$actual" == "$TITLE" ]] || { echo "verification mismatch: viewer.title expected=$TITLE actual=$actual" >&2; failures=$((failures + 1)); }
  fi
  if [[ -n "$DESCRIPTION" ]]; then
    actual=$(printf '%s' "$details" | "$JQ_BIN" -r '.viewer.description // empty')
    [[ "$actual" == "$DESCRIPTION" ]] || { echo "verification mismatch: viewer.description expected=$DESCRIPTION actual=$actual" >&2; failures=$((failures + 1)); }
  fi
  if [[ -n "$OG_IMAGE_PATH" ]]; then
    actual=$(printf '%s' "$details" | "$JQ_BIN" -r '.viewer.ogImagePath // empty')
    [[ "$actual" == "$OG_IMAGE_PATH" ]] || { echo "verification mismatch: viewer.ogImagePath expected=$OG_IMAGE_PATH actual=$actual" >&2; failures=$((failures + 1)); }
  fi
  if [[ -n "$TAGS_JSON" ]]; then
    actual=$(printf '%s' "$details" | "$JQ_BIN" -c '.tags // [] | sort')
    expected=$(printf '%s' "$TAGS_JSON" | "$JQ_BIN" -c '
      map(gsub("^[[:space:]]+|[[:space:]]+$"; "") | ascii_downcase)
      | map(select(length > 0 and length <= 32))
      | reduce .[] as $tag ([]; if index($tag) then . else . + [$tag] end)
      | .[0:50]
      | sort
    ')
    [[ "$actual" == "$expected" ]] || { echo "verification mismatch: tags expected=$expected actual=$actual" >&2; failures=$((failures + 1)); }
  fi
  [[ "$failures" -eq 0 ]] || die "$failures metadata verification check(s) failed"
  echo "metadata verification passed" >&2
}

if [[ "$METADATA_ONLY" == "true" ]]; then
  [[ -n "$API_KEY" ]] || die "--metadata-only requires an authenticated Site; set CRESAONE_API_KEY or ~/.cresaone/credentials"
  if ! has_viewer_fields && [[ -z "$TTL" && "$SPA_MODE" != "true" && -z "$TAGS_JSON" ]]; then
    die "--metadata-only requires --title, --description, --og-image-path, --ttl, --spa, or --tags"
  fi
  patch_metadata "$SLUG"
  apply_tags "$SLUG" "$CLIENT_HEADER_VALUE"
  [[ "$VERIFY" -eq 0 ]] || verify_site_metadata "$SLUG"
  site_details=$(fetch_site_details "$SLUG")
  if printf '%s' "$site_details" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    die "Site URL fetch failed: $(api_error_message "$site_details" "unexpected response")"
  fi
  SITE_URL=$(printf '%s' "$site_details" | "$JQ_BIN" -r '.siteUrl // empty')
  [[ -n "$SITE_URL" ]] || die "Site details returned no siteUrl"
  RESPONSE_EXPIRES=$(printf '%s' "$site_details" | "$JQ_BIN" -r '.expiresAt // empty')
  PERSISTENCE="unknown"
  if [[ -n "$RESPONSE_EXPIRES" ]]; then
    PERSISTENCE="expires_at"
  elif printf '%s' "$site_details" | "$JQ_BIN" -e 'has("expiresAt") and .expiresAt == null' >/dev/null; then
    PERSISTENCE="permanent"
  fi
  echo "$SITE_URL"
  echo "" >&2
  echo "publish_result.site_url=$SITE_URL" >&2
  echo "publish_result.slug=$SLUG" >&2
  echo "publish_result.action=metadata" >&2
  echo "publish_result.auth_mode=authenticated" >&2
  echo "publish_result.api_key_source=$API_KEY_SOURCE" >&2
  echo "publish_result.persistence=$PERSISTENCE" >&2
  echo "publish_result.expires_at=$RESPONSE_EXPIRES" >&2
  exit 0
fi

# Auto-load claim token from state file for slug updates (server uses it only for
# anonymous sites; harmless when an API key is also present).
if [[ "$CREATE" -eq 0 && -n "$SLUG" && -z "$CLAIM_TOKEN" && -f "$STATE_FILE" ]]; then
  CLAIM_TOKEN=$("$JQ_BIN" -r --arg s "$SLUG" '.publishes[$s].claimToken // empty' "$STATE_FILE" 2>/dev/null || true)
fi

if [[ -n "$FROM_DRIVE" ]]; then
  [[ -n "$API_KEY" ]] || die "--from-drive requires an account API key"
  BODY=$("$JQ_BIN" -n --arg d "$FROM_DRIVE" '{driveId:$d}')
  [[ -n "$DRIVE_VERSION" ]] && BODY=$(echo "$BODY" | "$JQ_BIN" --arg v "$DRIVE_VERSION" '.versionId = $v')
  [[ -n "$SLUG" ]] && BODY=$(echo "$BODY" | "$JQ_BIN" --arg s "$SLUG" '.slug = $s')
  if has_viewer_fields; then
    viewer=$(build_viewer_json "")
    BODY=$(echo "$BODY" | "$JQ_BIN" --argjson v "$viewer" '.viewer = $v')
  fi
  [[ "$SPA_MODE" == "true" ]] && BODY=$(echo "$BODY" | "$JQ_BIN" '.spaMode = true')

  echo "publishing from Drive..." >&2
  RESPONSE=$(curl -sS -X POST "$BASE_URL/api/v1/publish/from-drive" \
    -H "authorization: Bearer $API_KEY" \
    -H "x-cresaone-client: $CLIENT_HEADER_VALUE" \
    -H "content-type: application/json" \
    -d "$BODY")
  if echo "$RESPONSE" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
    err=$(echo "$RESPONSE" | "$JQ_BIN" -r '.error')
    die "$err"
  fi
  SITE_URL=$(echo "$RESPONSE" | "$JQ_BIN" -r '.siteUrl')
  OUT_SLUG=$(echo "$RESPONSE" | "$JQ_BIN" -r '.slug')
  CURRENT_VERSION=$(echo "$RESPONSE" | "$JQ_BIN" -r '.currentVersionId')
  DRIVE_VERSION_OUT=$(echo "$RESPONSE" | "$JQ_BIN" -r '.driveVersionId')
  echo "$SITE_URL"
  apply_tags "$OUT_SLUG" "$CLIENT_HEADER_VALUE"
  if [[ "$VERIFY" -eq 1 ]]; then
    echo "verification note: Drive publishes have no local file tree; verifying requested metadata only" >&2
    verify_site_metadata "$OUT_SLUG"
  fi
  echo "" >&2
  echo "publish_result.site_url=$SITE_URL" >&2
  echo "publish_result.slug=$OUT_SLUG" >&2
  echo "publish_result.action=from_drive" >&2
  echo "publish_result.auth_mode=authenticated" >&2
  echo "publish_result.api_key_source=$API_KEY_SOURCE" >&2
  echo "publish_result.persistence=permanent" >&2
  echo "publish_result.drive_id=$FROM_DRIVE" >&2
  echo "publish_result.drive_version_id=$DRIVE_VERSION_OUT" >&2
  echo "publish_result.current_version_id=$CURRENT_VERSION" >&2
  exit 0
fi

compute_sha256() {
  local f="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$f" | cut -d' ' -f1
  else
    shasum -a 256 "$f" | cut -d' ' -f1
  fi
}

guess_content_type() {
  local f="$1"
  local ext="${f##*.}"
  ext="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"
  case "$ext" in
    html|htm) echo "text/html; charset=utf-8" ;;
    css)      echo "text/css; charset=utf-8" ;;
    js|mjs|cjs) echo "text/javascript; charset=utf-8" ;;
    json)     echo "application/json; charset=utf-8" ;;
    jsonld)   echo "application/ld+json; charset=utf-8" ;;
    map)      echo "application/json; charset=utf-8" ;;
    md|txt|log) echo "text/plain; charset=utf-8" ;;
    csv)      echo "text/csv; charset=utf-8" ;;
    tsv)      echo "text/tab-separated-values; charset=utf-8" ;;
    yaml|yml) echo "application/yaml; charset=utf-8" ;;
    toml)     echo "application/toml; charset=utf-8" ;;
    svg)      echo "image/svg+xml" ;;
    png)      echo "image/png" ;;
    jpg|jpeg) echo "image/jpeg" ;;
    gif)      echo "image/gif" ;;
    webp)     echo "image/webp" ;;
    avif)     echo "image/avif" ;;
    bmp)      echo "image/bmp" ;;
    tif|tiff) echo "image/tiff" ;;
    heic)     echo "image/heic" ;;
    heif)     echo "image/heif" ;;
    ico)      echo "image/x-icon" ;;
    pdf)      echo "application/pdf" ;;
    wasm)     echo "application/wasm" ;;
    webmanifest) echo "application/manifest+json; charset=utf-8" ;;
    zip)      echo "application/zip" ;;
    gz)       echo "application/gzip" ;;
    tar)      echo "application/x-tar" ;;
    tgz)      echo "application/gzip" ;;
    parquet)  echo "application/vnd.apache.parquet" ;;
    sqlite|sqlite3|db) echo "application/vnd.sqlite3" ;;
    mp4)      echo "video/mp4" ;;
    m4v)      echo "video/mp4" ;;
    mov)      echo "video/quicktime" ;;
    webm)     echo "video/webm" ;;
    ogv)      echo "video/ogg" ;;
    mpeg|mpg) echo "video/mpeg" ;;
    avi)      echo "video/x-msvideo" ;;
    mp3)      echo "audio/mpeg" ;;
    wav)      echo "audio/wav" ;;
    flac)     echo "audio/flac" ;;
    aiff|aif|aifc) echo "audio/aiff" ;;
    alac)     echo "audio/mp4" ;;
    m4a)      echo "audio/mp4" ;;
    aac)      echo "audio/aac" ;;
    ogg|oga)  echo "audio/ogg" ;;
    opus)     echo "audio/opus" ;;
    midi|mid) echo "audio/midi" ;;
    caf)      echo "audio/x-caf" ;;
    weba)     echo "audio/webm" ;;
    xml)      echo "application/xml; charset=utf-8" ;;
    woff2)    echo "font/woff2" ;;
    woff)     echo "font/woff" ;;
    ttf)      echo "font/ttf" ;;
    otf)      echo "font/otf" ;;
    eot)      echo "application/vnd.ms-fontobject" ;;
    gltf)     echo "model/gltf+json" ;;
    glb)      echo "model/gltf-binary" ;;
    usdz)     echo "model/vnd.usdz+zip" ;;
    stl)      echo "model/stl" ;;
    *)
      local detected=""
      if command -v file >/dev/null 2>&1; then
        detected=$(file --brief --mime-type "$f" 2>/dev/null || true)
      fi
      echo "${detected:-application/octet-stream}"
      ;;
  esac
}

# Build file manifest as JSON array
FILES_JSON="[]"

if [[ -f "$TARGET" ]]; then
  sz=$(wc -c < "$TARGET" | tr -d ' ')
  ct=$(guess_content_type "$TARGET")
  bn=$(basename "$TARGET")
  h=$(compute_sha256 "$TARGET")
  FILES_JSON=$("$JQ_BIN" -n --arg p "$bn" --argjson s "$sz" --arg c "$ct" --arg h "$h" \
    '[{"path":$p,"size":$s,"contentType":$c,"hash":$h}]')
  FILE_MAP=$("$JQ_BIN" -n --arg p "$bn" --arg a "$(cd "$(dirname "$TARGET")" && pwd)/$(basename "$TARGET")" \
    '{($p):$a}')
elif [[ -d "$TARGET" ]]; then
  FILE_MAP="{}"
  while IFS= read -r -d '' f; do
    rel="${f#$TARGET/}"
    [[ "$rel" == ".DS_Store" ]] && continue
    [[ "$(basename "$rel")" == ".DS_Store" ]] && continue
    # Local state and claim tokens stay here; only the Site Data manifest ships.
    [[ "$rel" == .cresaone/* && "$rel" != ".cresaone/data.json" ]] && continue
    # A key file beside the Site must never become a public URL.
    [[ "$(basename "$rel")" == "cresaone_credentials.txt" ]] && continue
    sz=$(wc -c < "$f" | tr -d ' ')
    ct=$(guess_content_type "$f")
    h=$(compute_sha256 "$f")
    abs=$(cd "$(dirname "$f")" && pwd)/$(basename "$f")
    FILES_JSON=$(echo "$FILES_JSON" | "$JQ_BIN" --arg p "$rel" --argjson s "$sz" --arg c "$ct" --arg h "$h" \
      '. + [{"path":$p,"size":$s,"contentType":$c,"hash":$h}]')
    FILE_MAP=$(echo "$FILE_MAP" | "$JQ_BIN" --arg p "$rel" --arg a "$abs" '. + {($p):$a}')
  done < <(find "$TARGET" -type f -print0 | sort -z)
else
  die "not a file or directory: $TARGET"
fi

file_count=$(echo "$FILES_JSON" | "$JQ_BIN" 'length')
[[ "$file_count" -gt 0 ]] || die "no files found"

verify_live_files() {
  local slug="$1"
  local site_url="$2"
  local verifiable verifiable_count selected selected_count failures=0 index=0
  local temp_dir file_path expected_type local_file encoded_path verify_url headers_file body_file
  local http_code actual_type local_hash live_hash local_size live_size normalized_expected normalized_actual

  if [[ -n "$API_KEY" ]]; then
    local access_response access_mode
    access_response=$(curl -sS -X GET "$BASE_URL/api/v1/publish/$slug/access" \
      -H "authorization: Bearer $API_KEY" \
      -H "x-cresaone-client: $CLIENT_HEADER_VALUE")
    if ! printf '%s' "$access_response" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
      access_mode=$(printf '%s' "$access_response" | "$JQ_BIN" -r '.access.mode // "anyone_with_link"')
      if [[ "$access_mode" != "anyone_with_link" ]]; then
        die "publish succeeded, but live byte verification is unavailable for $access_mode Sites; rerun with --no-verify and verify owner metadata separately"
      fi
    fi
  fi

  # Visitors can never fetch the Site Data manifest, so it has no live bytes to compare.
  verifiable=$(printf '%s' "$FILES_JSON" | "$JQ_BIN" -c 'map(select(.path != ".cresaone/data.json"))')
  verifiable_count=$(printf '%s' "$verifiable" | "$JQ_BIN" 'length')
  selected=$(printf '%s' "$verifiable" | "$JQ_BIN" -c --argjson limit "$VERIFY_LIMIT" --arg og "${OG_IMAGE_PATH#/}" '
    ([.[0:$limit][]] + [.[] | select(
      ((.contentType // "") | startswith("text/html")) or
      ($og != "" and .path == $og)
    )]) | unique_by(.path)
  ')
  selected_count=$(printf '%s' "$selected" | "$JQ_BIN" 'length')
  if [[ "$selected_count" -lt "$verifiable_count" ]]; then
    echo "verifying $selected_count of $verifiable_count files (first $VERIFY_LIMIT plus all HTML and selected OG image)..." >&2
  else
    echo "verifying $selected_count live files..." >&2
  fi

  temp_dir=$(native_path "$(mktemp -d)")
  while [[ "$index" -lt "$selected_count" ]]; do
    file_path=$(printf '%s' "$selected" | "$JQ_BIN" -r ".[$index].path")
    expected_type=$(printf '%s' "$selected" | "$JQ_BIN" -r ".[$index].contentType // \"application/octet-stream\"")
    local_file=$(printf '%s' "$FILE_MAP" | "$JQ_BIN" -r --arg path "$file_path" '.[$path] // empty')
    headers_file="$temp_dir/headers-$index"
    body_file="$temp_dir/body-$index"
    encoded_path=$(printf '%s' "$file_path" | "$JQ_BIN" -sRr @uri | sed 's/%2F/\//g')
    verify_url="${site_url%/}/$encoded_path?cresaverify=$(date +%s)-$index"
    http_code=$(curl -sS -D "$headers_file" -o "$body_file" -w '%{http_code}' "$verify_url" || true)
    actual_type=$(awk 'tolower($0) ~ /^content-type:/ { sub(/\r$/, ""); sub(/^[^:]*:[[:space:]]*/, ""); value=$0 } END { print value }' "$headers_file")

    if [[ ! -f "$local_file" || ! "$http_code" =~ ^[0-9]{3}$ || "$http_code" -lt 200 || "$http_code" -ge 300 ]]; then
      echo "verification failed: $file_path HTTP ${http_code:-unknown}" >&2
      failures=$((failures + 1))
      index=$((index + 1))
      continue
    fi

    local_hash=$(compute_sha256 "$local_file")
    live_hash=$(compute_sha256 "$body_file")
    local_size=$(wc -c < "$local_file" | tr -d ' ')
    live_size=$(wc -c < "$body_file" | tr -d ' ')
    normalized_expected=$(printf '%s' "$expected_type" | tr '[:upper:]' '[:lower:]' | tr -d ' ')
    normalized_actual=$(printf '%s' "$actual_type" | tr '[:upper:]' '[:lower:]' | tr -d ' ')

    if [[ "$local_hash" != "$live_hash" || "$local_size" != "$live_size" ]]; then
      echo "verification failed: $file_path" >&2
      echo "  local hash=$local_hash size=$local_size" >&2
      echo "  live  hash=$live_hash size=$live_size" >&2
      failures=$((failures + 1))
    fi
    if [[ "$normalized_expected" != "$normalized_actual" ]]; then
      echo "verification failed: $file_path content-type expected=$expected_type actual=${actual_type:-missing}" >&2
      failures=$((failures + 1))
    fi
    index=$((index + 1))
  done
  rm -rf "$temp_dir"

  [[ "$failures" -eq 0 ]] || die "$failures live verification check(s) failed"
  echo "live file verification passed" >&2
  verify_site_metadata "$slug"
}

# Build request body
BODY=$(echo "$FILES_JSON" | "$JQ_BIN" '{files: .}')

if [[ -n "$TTL" ]]; then
  BODY=$(echo "$BODY" | "$JQ_BIN" --argjson t "$TTL" '.ttlSeconds = $t')
fi

if has_viewer_fields; then
  # New Sites have no existing viewer metadata to merge, so skip the GET.
  if [[ "$CREATE" -eq 1 ]]; then
    viewer=$(build_viewer_json "")
  else
    viewer=$(build_viewer_json "$SLUG")
  fi
  BODY=$(echo "$BODY" | "$JQ_BIN" --argjson v "$viewer" '.viewer = $v')
fi

if [[ "$CREATE" -eq 0 && -n "$CLAIM_TOKEN" && -n "$SLUG" ]]; then
  BODY=$(echo "$BODY" | "$JQ_BIN" --arg ct "$CLAIM_TOKEN" '.claimToken = $ct')
fi

if [[ "$SPA_MODE" == "true" ]]; then
  BODY=$(echo "$BODY" | "$JQ_BIN" '.spaMode = true')
fi

# Determine endpoint and method
if [[ "$CREATE" -eq 1 ]]; then
  if [[ -n "$SLUG" ]]; then
    require_owner_auth "--create --slug"
    BODY=$(echo "$BODY" | "$JQ_BIN" --arg s "$SLUG" '.slug = $s')
  fi
  URL="$BASE_URL/api/v1/publish"
  METHOD="POST"
elif [[ -n "$SLUG" ]]; then
  URL="$BASE_URL/api/v1/publish/$SLUG"
  METHOD="PUT"
else
  URL="$BASE_URL/api/v1/publish"
  METHOD="POST"
fi

# Build auth header
AUTH_ARGS=()
if [[ -n "$API_KEY" ]]; then
  AUTH_ARGS=(-H "authorization: Bearer $API_KEY")
fi

AUTH_MODE="anonymous"
if [[ -n "$API_KEY" ]]; then
  AUTH_MODE="authenticated"
fi

CLIENT_ARGS=(-H "x-cresaone-client: $CLIENT_HEADER_VALUE")

# Step 1: Create/update publish
echo "creating publish ($file_count files)..." >&2
RESPONSE=$(curl -sS -X "$METHOD" "$URL" \
  "${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"}" \
  "${CLIENT_ARGS[@]+"${CLIENT_ARGS[@]}"}" \
  -H "content-type: application/json" \
  -d "$BODY")

# Check for errors
if echo "$RESPONSE" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
  err=$(echo "$RESPONSE" | "$JQ_BIN" -r '.error')
  details=$(echo "$RESPONSE" | "$JQ_BIN" -r '.details // empty')
  die "$err${details:+ ($details)}"
fi

OUT_SLUG=$(echo "$RESPONSE" | "$JQ_BIN" -r '.slug')
VERSION_ID=$(echo "$RESPONSE" | "$JQ_BIN" -r '.upload.versionId')
FINALIZE_URL=$(echo "$RESPONSE" | "$JQ_BIN" -r '.upload.finalizeUrl')
SITE_URL=$(echo "$RESPONSE" | "$JQ_BIN" -r '.siteUrl')
UPLOAD_COUNT=$(echo "$RESPONSE" | "$JQ_BIN" '.upload.uploads | length')
SKIPPED_COUNT=$(echo "$RESPONSE" | "$JQ_BIN" '.upload.skipped // [] | length')

[[ "$OUT_SLUG" != "null" ]] || die "unexpected response: $RESPONSE"

# Step 2: Upload files (skipped files are unchanged from previous version)
if [[ "$SKIPPED_COUNT" -gt 0 ]]; then
  echo "uploading $UPLOAD_COUNT files ($SKIPPED_COUNT unchanged, skipped)..." >&2
else
  echo "uploading $UPLOAD_COUNT files..." >&2
fi
upload_errors=0
upload_headers=$(native_path "$(mktemp)")
trap 'rm -f "$upload_headers"' EXIT

for i in $(seq 0 $((UPLOAD_COUNT - 1))); do
  upload_path=$(echo "$RESPONSE" | "$JQ_BIN" -r ".upload.uploads[$i].path")
  upload_url=$(echo "$RESPONSE" | "$JQ_BIN" -r ".upload.uploads[$i].url")
  upload_ct=$(echo "$RESPONSE" | "$JQ_BIN" -r ".upload.uploads[$i].headers[\"Content-Type\"] // empty")

  if [[ -f "$TARGET" && ! -d "$TARGET" ]]; then
    local_file="$TARGET"
  else
    local_file=$(echo "$FILE_MAP" | "$JQ_BIN" -r --arg p "$upload_path" '.[$p]')
  fi

  if [[ ! -f "$local_file" ]]; then
    echo "warning: missing local file for $upload_path" >&2
    upload_errors=$((upload_errors + 1))
    continue
  fi

  ct_args=()
  if [[ -n "$upload_ct" ]]; then
    ct_args=(-H "Content-Type: $upload_ct")
  else
    ct_args=(-H "Content-Type: $(guess_content_type "$local_file")")
  fi

  # Retry only the same file PUT, never create/update or finalize. The server
  # acknowledges identical pending-file retries without overwriting stored bytes.
  for attempt in 1 2 3 4; do
    upload_exit=0
    http_code=$(curl -sS --connect-timeout 10 --max-time 60 -D "$upload_headers" \
      -o "$NULL_OUT" -w "%{http_code}" -X PUT "$upload_url" \
      "${ct_args[@]+"${ct_args[@]}"}" \
      --data-binary "@$(native_path "$local_file")") || upload_exit=$?
    case "$upload_exit:$http_code" in
      0:2[0-9][0-9]) break ;;
      0:408|0:429|0:500|0:502|0:503|0:504|6:*|7:*|18:*|28:*|52:*|55:*|56:*) ;;
      *) break ;; # Auth, validation, conflict, TLS, and local-file errors fail closed.
    esac
    [[ "$attempt" -lt 4 ]] || break
    delay=$((1 << (attempt - 1)))
    retry_after=$(awk 'tolower($1) == "retry-after:" { sub(/\r$/, ""); sub(/^[^:]*:[[:space:]]*/, ""); value=$0 } END { print value }' "$upload_headers")
    if [[ -n "$retry_after" ]]; then
      # Do not retry sooner than the server permits. Long/date delays require
      # explicit recovery instead of an unbounded automatic sleep.
      [[ "$retry_after" =~ ^[0-9]{1,2}$ ]] || break
      retry_after=$((10#$retry_after))
      [[ "$retry_after" -le 30 ]] || break
      [[ "$retry_after" -le "$delay" ]] || delay="$retry_after"
    fi
    echo "retrying upload for $upload_path (attempt $((attempt + 1))/4 in ${delay}s)" >&2
    sleep "$delay"
  done

  if [[ "$upload_exit" -ne 0 || ! "$http_code" =~ ^2[0-9][0-9]$ ]]; then
    echo "warning: upload failed for $upload_path (HTTP $http_code, curl $upload_exit)" >&2
    upload_errors=$((upload_errors + 1))
  fi
done

rm -f "$upload_headers"
trap - EXIT

[[ "$upload_errors" -eq 0 ]] || die "$upload_errors file(s) failed to upload; version $VERSION_ID remains pending (not finalized). Inspect it before resuming or explicitly cancelling."

# Step 3: Finalize
echo "finalizing..." >&2
FIN_RESPONSE=$(curl -sS -X POST "$FINALIZE_URL" \
  "${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"}" \
  "${CLIENT_ARGS[@]+"${CLIENT_ARGS[@]}"}" \
  -H "content-type: application/json" \
  -d "{\"versionId\":\"$VERSION_ID\"}")

if echo "$FIN_RESPONSE" | "$JQ_BIN" -e '.error' >/dev/null 2>&1; then
  err=$(echo "$FIN_RESPONSE" | "$JQ_BIN" -r '.error')
  die "finalize failed: $err"
fi

# Save state
mkdir -p "$STATE_DIR"
if [[ -f "$STATE_FILE" ]]; then
  STATE=$(cat "$STATE_FILE")
else
  STATE='{"publishes":{}}'
fi

entry=$("$JQ_BIN" -n --arg s "$SITE_URL" '{siteUrl: $s}')

RESPONSE_CLAIM_TOKEN=$(echo "$RESPONSE" | "$JQ_BIN" -r '.claimToken // empty')
RESPONSE_CLAIM_URL=$(echo "$RESPONSE" | "$JQ_BIN" -r '.claimUrl // empty')
RESPONSE_EXPIRES=$(echo "$RESPONSE" | "$JQ_BIN" -r '.expiresAt // empty')
RESPONSE_PUBLISHER_SESSION=$(echo "$RESPONSE" | "$JQ_BIN" -r '.publisherSession // empty')
RESPONSE_PUBLISHER_SESSION_EXPIRES=$(echo "$RESPONSE" | "$JQ_BIN" -r '.publisherSessionExpiresAt // empty')

# Updates do not return the claim token again. Keep the one this run used, so
# an update never leaves the Site unclaimable.
if [[ -z "$RESPONSE_CLAIM_TOKEN" && -n "$CLAIM_TOKEN" && "$AUTH_MODE" == "anonymous" ]]; then
  RESPONSE_CLAIM_TOKEN="$CLAIM_TOKEN"
fi

[[ -n "$RESPONSE_CLAIM_TOKEN" ]] && entry=$(echo "$entry" | "$JQ_BIN" --arg v "$RESPONSE_CLAIM_TOKEN" '.claimToken = $v')
[[ -n "$RESPONSE_CLAIM_URL" ]] && entry=$(echo "$entry" | "$JQ_BIN" --arg v "$RESPONSE_CLAIM_URL" '.claimUrl = $v')
[[ -n "$RESPONSE_EXPIRES" ]] && entry=$(echo "$entry" | "$JQ_BIN" --arg v "$RESPONSE_EXPIRES" '.expiresAt = $v')
[[ -n "$RESPONSE_PUBLISHER_SESSION" ]] && entry=$(echo "$entry" | "$JQ_BIN" --arg v "$RESPONSE_PUBLISHER_SESSION" '.publisherSession = $v')
[[ -n "$RESPONSE_PUBLISHER_SESSION_EXPIRES" ]] && entry=$(echo "$entry" | "$JQ_BIN" --arg v "$RESPONSE_PUBLISHER_SESSION_EXPIRES" '.publisherSessionExpiresAt = $v')

# Merge, never replace: fields an update omits (claim token, claim URL,
# publisher session) must survive every later publish of the same slug.
STATE=$(echo "$STATE" | "$JQ_BIN" --arg slug "$OUT_SLUG" --argjson e "$entry" '.publishes[$slug] = ((.publishes[$slug] // {}) + $e)')
save_state_json "$STATE"

if [[ "$AUTH_MODE" == "anonymous" ]]; then
  page_file=""
  if [[ -d "$TARGET" && -f "$TARGET/index.html" ]]; then page_file="$TARGET/index.html"
  elif [[ -f "$TARGET" && "$TARGET" == *.htm* ]]; then page_file="$TARGET"; fi
  page_title="$TITLE"
  page_fingerprint=""
  if [[ -n "$page_file" ]]; then
    if [[ -z "$page_title" ]]; then
      page_title=$(tr -d '\r\n' < "$page_file" | grep -o '<title>[^<]*</title>' | head -n 1 | sed -e 's/<title>//' -e 's#</title>##' || true)
    fi
    sed '/<!-- cresa-one:meta:start -->/,/<!-- cresa-one:meta:end -->/d' "$page_file" > "$STATE_DIR/.fingerprint.tmp"
    page_fingerprint=$(compute_sha256 "$STATE_DIR/.fingerprint.tmp")
    rm -f "$STATE_DIR/.fingerprint.tmp"
  fi
  source_path=""
  [[ -z "$TARGET" ]] || source_path=$(cd "$(dirname "$TARGET")" && pwd)/$(basename "$TARGET")
  reg_entry=$(echo "$entry" | "$JQ_BIN" --arg t "$page_title" --arg f "$page_fingerprint" --arg p "$source_path" \
    --arg u "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '. + {title:$t, pageFingerprint:$f, sourcePath:$p, updatedAt:$u} | with_entries(select(.value != ""))')
  registry_merge "$OUT_SLUG" "$reg_entry"
fi

apply_tags "$OUT_SLUG" "$CLIENT_HEADER_VALUE"

if [[ "$VERIFY" -eq 1 ]]; then
  verify_live_files "$OUT_SLUG" "$SITE_URL"
else
  echo "post-publish verification skipped (--no-verify)" >&2
fi

# Output
echo "$SITE_URL"

PERSISTENCE="permanent"
if [[ -n "$RESPONSE_EXPIRES" ]]; then
  PERSISTENCE="expires_at"
elif [[ "$AUTH_MODE" == "anonymous" ]]; then
  PERSISTENCE="unknown"
fi

SAFE_CLAIM_URL=""
if [[ -n "$RESPONSE_CLAIM_URL" && "$RESPONSE_CLAIM_URL" == https://* ]]; then
  SAFE_CLAIM_URL="$RESPONSE_CLAIM_URL"
fi

ACTION="create"
if [[ "$CREATE" -eq 0 && -n "$SLUG" ]]; then
  ACTION="update"
fi

echo "" >&2
echo "publish_result.site_url=$SITE_URL" >&2
echo "publish_result.slug=$OUT_SLUG" >&2
echo "publish_result.action=$ACTION" >&2
echo "publish_result.auth_mode=$AUTH_MODE" >&2
echo "publish_result.api_key_source=$API_KEY_SOURCE" >&2
echo "publish_result.persistence=$PERSISTENCE" >&2
echo "publish_result.expires_at=$RESPONSE_EXPIRES" >&2
echo "publish_result.claim_url=$SAFE_CLAIM_URL" >&2

if [[ "$AUTH_MODE" == "authenticated" ]]; then
  if [[ -n "$RESPONSE_EXPIRES" ]]; then
    echo "authenticated publish (expires at $RESPONSE_EXPIRES, saved to your account)" >&2
  else
    echo "authenticated publish (permanent, saved to your account)" >&2
  fi
else
  if [[ -n "$RESPONSE_EXPIRES" ]]; then
    echo "anonymous publish (expires at $RESPONSE_EXPIRES)" >&2
  else
    echo "anonymous publish (expiry not returned; confirm Site status)" >&2
  fi
  if [[ -n "$SAFE_CLAIM_URL" ]]; then
    echo "claim URL: $SAFE_CLAIM_URL" >&2
  fi
  if [[ -n "$RESPONSE_CLAIM_TOKEN" ]]; then
    echo "claim token saved to $STATE_FILE and $ANON_REGISTRY" >&2
    echo "claim it later with: publish.sh --claim $OUT_SLUG" >&2
  fi
fi

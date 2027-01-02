#!/system/bin/sh
set -u
MODDIR=${MODDIR:-/data/adb/modules/az_release_updater}
CONFIG="$MODDIR/config.conf"
STATE="$MODDIR/state"
mkdir -p "$STATE"
[ -f "$CONFIG" ] && . "$CONFIG"
GITHUB_OWNER=${GITHUB_OWNER:-HereLiesAz}
GITHUB_TOKEN=${GITHUB_TOKEN:-}
AAPT_BIN=${AAPT_BIN:-aapt}
EXCLUDED_REPOS=${EXCLUDED_REPOS:-}
EXCLUDED_PACKAGES=${EXCLUDED_PACKAGES:-}
MAX_APK_BYTES=${MAX_APK_BYTES:-314572800}
API="https://api.github.com"
UA="Az-Release-Updater/0.1.0"

log() { printf '%s %s\n' "$(date '+%F %T' 2>/dev/null || date)" "$*"; }
fail() { log "ERROR: $*"; }
csv_has() { case ",$1," in *",$2,"*) return 0;; *) return 1;; esac; }

http_get() {
  if [ -n "$GITHUB_TOKEN" ]; then
    curl -fsSL --connect-timeout 15 --max-time 90 -H "Authorization: Bearer $GITHUB_TOKEN" \
      -H "Accept: application/vnd.github+json" -H "User-Agent: $UA" "$1"
  else
    curl -fsSL --connect-timeout 15 --max-time 90 -H "Accept: application/vnd.github+json" \
      -H "User-Agent: $UA" "$1"
  fi
}

# The GitHub REST responses used here are compact JSON. This extracts simple,
# unescaped string fields only; no field is evaluated as shell code.
field_values() {
  sed 's/},{/}\n{/g' | grep -o "\"$1\":\"[^\"]*\"" | sed "s/^\"$1\":\"//;s/\"$//"
}
apk_info() {
  "$AAPT_BIN" dump badging "$1" 2>/dev/null | awk '
    /^package: name=/ {
      if (match($0, /name='\''[^'\'']+'\''/)) { pkg=substr($0,RSTART+6,RLENGTH-7) }
      if (match($0, /versionCode='\''[0-9]+'\''/)) { ver=substr($0,RSTART+12,RLENGTH-13) }
    }
    END { if (pkg != "" && ver != "") print pkg "|" ver }
  '
}
installed_code() {
  dumpsys package "$1" 2>/dev/null |
    sed -n 's/.*versionCode=\([0-9][0-9]*\).*/\1/p' | head -n 1
}
installer_for() {
  out=$(cmd package get-install-source "$1" 2>/dev/null || true)
  [ -n "$out" ] || out=$(pm list packages -i "$1" 2>/dev/null | head -n 1)
  printf '%s' "$out" | grep -Eo 'com\.android\.vending' | head -n 1
}
download_apk() {
  curl -fL --retry 2 --connect-timeout 20 --max-time 300 -A "$UA" "$1" -o "$2" || return 1
  [ -s "$2" ] || return 1
  bytes=$(wc -c <"$2" | tr -d ' ')
  [ "$bytes" -le "$MAX_APK_BYTES" ] || { rm -f "$2"; fail "APK exceeds size limit"; return 1; }
  unzip -t "$2" >/dev/null 2>&1 || { rm -f "$2"; fail "Invalid APK archive"; return 1; }
}
process_apk() {
  repo=$1; tag=$2; url=$3; asset=$4
  tmp="$STATE/apk-${$}.apk"
  log "Inspecting $repo $tag $asset"
  download_apk "$url" "$tmp" || { fail "Download failed: $repo"; return; }
  info=$(apk_info "$tmp")
  case "$info" in *'|'*) ;; *) rm -f "$tmp"; fail "Cannot read APK metadata; check AAPT_BIN"; return;; esac
  pkg=${info%%|*}; remote=${info#*|}
  case "$remote" in ''|*[!0-9]*) rm -f "$tmp"; fail "Invalid versionCode"; return;; esac
  if csv_has "$EXCLUDED_PACKAGES" "$pkg"; then rm -f "$tmp"; log "Excluded package $pkg"; return; fi

  if pm path "$pkg" >/dev/null 2>&1; then
    installer=$(installer_for "$pkg")
    if [ "$installer" = "com.android.vending" ]; then
      rm -f "$tmp"; log "Protected Play Store app: $pkg"; return
    fi
    local=$(installed_code "$pkg")
    case "$local" in ''|*[!0-9]*) rm -f "$tmp"; fail "Cannot determine installed version for $pkg; refusing"; return;; esac
    if [ "$remote" -le "$local" ]; then rm -f "$tmp"; log "Current: $pkg ($local)"; return; fi
    log "Updating non-Play app $pkg: $local -> $remote"
    result=$(pm install -r "$tmp" 2>&1); status=$?
  else
    log "Installing missing app $pkg from $repo"
    result=$(pm install "$tmp" 2>&1); status=$?
  fi
  rm -f "$tmp"
  if [ "$status" -eq 0 ]; then log "PackageManager succeeded: $pkg"; else fail "$pkg: $result"; fi
}

run_scan() {
  [ "$(id -u)" = 0 ] || { fail "Root required"; return 1; }
  for bin in curl unzip "$AAPT_BIN"; do command -v "$bin" >/dev/null 2>&1 || { fail "Missing dependency: $bin"; return 1; }; done
  [ -n "$GITHUB_OWNER" ] || { fail "GITHUB_OWNER is empty"; return 1; }
  log "Starting scan for $GITHUB_OWNER"
  page=1; repos_seen=0
  while [ "$page" -le 20 ]; do
    if [ -n "$GITHUB_TOKEN" ]; then
      json=$(http_get "$API/user/repos?visibility=all&affiliation=owner&per_page=100&page=$page") || {
        fail "Authenticated repository listing failed on page $page"; return 1;
      }
      names=$(printf '%s' "$json" | field_values full_name | sed "s#^$GITHUB_OWNER/##")
    else
      json=$(http_get "$API/users/$GITHUB_OWNER/repos?per_page=100&page=$page&type=owner") || {
        fail "Public repository listing failed on page $page"; return 1;
      }
      names=$(printf '%s' "$json" | field_values full_name | sed "s#^$GITHUB_OWNER/##")
    fi
    [ -n "$names" ] || break
    count=$(printf '%s\n' "$names" | grep -c .)
    for repo in $names; do
      if csv_has "$EXCLUDED_REPOS" "$repo"; then log "Excluded repository $repo"; continue; fi
      repos_seen=$((repos_seen + 1))
      release=$(http_get "$API/repos/$GITHUB_OWNER/$repo/releases/latest" 2>/dev/null || true)
      [ -n "$release" ] || continue
      tag=$(printf '%s' "$release" | grep -o '"tag_name":"[^"]*"' | head -n 1 | sed 's/"tag_name":"//;s/"$//')
      [ -n "$tag" ] || continue
      assets=$(printf '%s' "$release" | sed 's/},{/}\n{/g' | grep '"browser_download_url"' | grep -i '\.apk"' || true)
      [ -n "$assets" ] || continue
      printf '%s\n' "$assets" | while IFS= read -r line; do
        url=$(printf '%s' "$line" | sed -n 's/.*"browser_download_url":"\([^"]*\.apk\)".*/\1/p')
        asset=$(printf '%s' "$line" | sed -n 's/.*"name":"\([^"]*\)".*/\1/p')
        [ -n "$url" ] && process_apk "$repo" "$tag" "$url" "${asset:-release.apk}"
      done
    done
    [ "$count" -lt 100 ] && break
    page=$((page + 1))
  done
  log "Scan complete. Repositories examined: $repos_seen"
}
show_status() {
  echo "Az Release Updater"
  echo "Owner: $GITHUB_OWNER"
  echo "AAPT: $AAPT_BIN"
  echo "Log: $MODDIR/updater.log"
  tail -n 30 "$MODDIR/updater.log" 2>/dev/null || true
}

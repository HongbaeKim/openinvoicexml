#!/usr/bin/env bash
# Shared download helper for scripts/setup-*.sh (sourced, not run directly).
#
# download_archive URL DEST
#   Downloads URL to DEST and checks that the file is a complete archive before it replaces DEST:
#   .jar/.zip with `unzip -tq`, .tar.gz with `gzip -t`. On any failure it prints an error naming
#   the URL, deletes the partial file, leaves an existing DEST untouched and returns 1, so the
#   calling script (set -euo pipefail) stops in its setup step instead of leaving a broken file
#   for the tests to trip over.
#
# curl flags:
#   -f  an HTTP error (404, 502, ...) is a failure; without it curl saves the error page as the file
#   -sS silent, but still print curl's own error message
#   -L  follow GitHub's redirects to its download host
#   --retry 3 --retry-connrefused  retry transient failures (timeouts, 408, 429, 5xx, refused
#       connections); a permanent error like 404 fails at once

download_archive() {
  local url="$1" dest="$2"
  local part="${dest}.part"

  rm -f "$part"
  if ! curl -fsSL --retry 3 --retry-connrefused -o "$part" "$url"; then
    rm -f "$part"
    echo "Error: download failed: $url" >&2
    return 1
  fi

  local ok=0
  case "$dest" in
    *.jar | *.zip) unzip -tq "$part" >/dev/null 2>&1 && ok=1 ;;
    *.tar.gz) gzip -t "$part" >/dev/null 2>&1 && ok=1 ;;
    *)
      rm -f "$part"
      echo "Error: download_archive does not know how to check $dest (expected .jar, .zip or .tar.gz)" >&2
      return 1
      ;;
  esac
  if [ "$ok" -ne 1 ]; then
    rm -f "$part"
    echo "Error: downloaded file is not a valid archive (broken or incomplete download): $url" >&2
    return 1
  fi

  mv -f "$part" "$dest"
}

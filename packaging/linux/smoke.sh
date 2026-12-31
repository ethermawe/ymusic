#!/usr/bin/env bash
set -euo pipefail
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
export HOME=$profile XDG_RUNTIME_DIR=$profile XDG_DATA_HOME=$profile/data XDG_CONFIG_HOME=$profile/config XDG_CACHE_HOME=$profile/cache
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
rc=0
timeout -k 5s 12s "$@" >"$profile/startup.log" 2>&1 || rc=$?
find "$profile" -type f -name "*.log" ! -name startup.log -exec cat {} + >>"$profile/startup.log"
tail -22 "$profile/startup.log"
[[ $rc == 124 ]]
grep -q 'Starting Yandex Music' "$profile/startup.log"
! grep -E 'failed to load component|is not installed|cannot open shared object|Could not load the Qt platform plugin' "$profile/startup.log"

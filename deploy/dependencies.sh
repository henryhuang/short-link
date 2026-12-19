#!/usr/bin/env bash
# Run from a fresh release directory on the target Linux host.
set -euo pipefail
export PATH=/opt/short-link/runtime/bin:/usr/bin:/bin
previous=${1:-}
key=$(sha256sum package.json package-lock.json | sha256sum | cut -d' ' -f1)-$(node -p 'process.versions.modules')
if [[ -n $previous && -f $previous/.dependency-key && $(cat "$previous/.dependency-key") == "$key" ]]; then
  cp -a "$previous/node_modules" .
else
  # Compile native bindings against the installed Node headers, outside the app account.
  npm_config_nodedir=/opt/short-link/runtime npm_config_build_from_source=true \
    npm ci --omit=dev --no-fund --no-audit
fi
node -e "const db = require('better-sqlite3')(':memory:'); db.close()"
printf '%s\n' "$key" > .dependency-key

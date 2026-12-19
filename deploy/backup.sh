#!/usr/bin/env bash
set -euo pipefail
umask 077
export TZ=Asia/Shanghai
source_db=/app/short-link/data/short-link.db
directory=/var/backups/short-link
[[ -s $source_db ]] || { echo 'Missing or empty production database' >&2; exit 1; }
cd "$directory"
exec 9>.backup.lock
flock -n 9
day=$(date +%F)
tmp=$(mktemp .snapshot.XXXXXXXX)
trap 'rm -f -- "$tmp"' EXIT
sqlite3 -readonly -bail -cmd '.timeout 15000' "$source_db" ".backup '$tmp'"
[[ $(sqlite3 -readonly -bail "$tmp" 'PRAGMA integrity_check;') == ok ]]
sqlite3 -readonly -bail "$tmp" 'SELECT code, target_url, visits FROM mappings LIMIT 0; SELECT 1 FROM sessions LIMIT 0;'
mv -fT "$tmp" "short-link-$day.db"
# Keep today and the preceding 29 calendar days. Only prune after successful validation.
cutoff=$(date -d "$day 29 days ago" +%F)
for file in short-link-????-??-??.db; do
  [[ $file =~ ^short-link-([0-9]{4}-[0-9]{2}-[0-9]{2})\.db$ ]] || continue
  if [[ ${BASH_REMATCH[1]} < $cutoff ]]; then
    rm -- "$file"
  fi
done
echo "Verified short-link-$day.db"

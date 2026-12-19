#!/usr/bin/env bash
# Run over SSH as the deployment user on a Linux host.
set -euo pipefail
umask 022
cd /opt/short-link
exec 9>releases/.deploy.lock
flock -n 9 || { echo 'Another deployment is running' >&2; exit 1; }

id=${1:?Missing release ID}
[[ $id =~ ^[0-9a-f]{40}-[0-9]+-[0-9]+$ ]] || exit 1
release="releases/$id"
archive="$release.tar.gz"
port=$(sed -n 's/^PORT=//p' /etc/default/short-link)
[[ $port =~ ^[0-9]+$ && -d runtime && -s $archive ]] || {
	echo 'Check /etc/default/short-link, runtime and uploaded archive' >&2
	exit 1
}
previous=''
if [[ -L current ]]; then
	previous=$(readlink current)
	[[ -f $previous/server/index.js ]]
elif [[ -e current ]]; then
	echo 'current must be a symlink' >&2
	exit 1
fi

switch_to() {
	ln -s "$1" ".current-$id"
	mv -Tf ".current-$id" current
}

restart_and_check() {
	/usr/bin/systemctl restart short-link.service || return 1
	for ((i=0; i<20; i++)); do
		sleep 1
		if curl -fsS --max-time 2 "http://127.0.0.1:$port/api/health" | grep -qx '{"status":"ok"}' &&
			/usr/bin/systemctl is-active --quiet short-link.service; then
			return 0
		fi
	done
	return 1
}

trap 'rm -f "$archive" ".current-$id"' EXIT
mkdir "$release"
tar -xzf "$archive" -C "$release" --no-same-owner
[[ -s $release/server/index.js && -s $release/package.json ]]
[[ -s $release/dist/index.html && -s $release/package-lock.json ]]
chown short-link-build "$release"
(
  cd "$release"
  sudo -Hu short-link-build bash deploy/dependencies.sh /opt/short-link/current
)
chown -R root:root "$release"
chmod -R u=rwX,go=rX "$release"
switch_to "$release"
if ! restart_and_check; then
	echo 'Deployment failed. Check journalctl -u short-link.service' >&2
	if [[ -n $previous ]]; then
		switch_to "$previous"
		restart_and_check || { echo 'Rollback failed' >&2; exit 1; }
		echo "Restored $previous" >&2
	else
		echo 'No previous Node release available' >&2
	fi
	exit 1
fi
echo "Running $release (previous: ${previous:-none})"

# Keep five releases, always protecting the current and previous targets.
keep=3
while read -r directory; do
	[[ $directory == "$release" || $directory == "$previous" ]] && continue
	if ((keep > 0)); then
		keep=$((keep - 1))
	else
		rm -rf -- "$directory"
	fi
done < <(find releases -regextype posix-extended -mindepth 1 -maxdepth 1 -type d \
	-regex 'releases/[0-9a-f]{40}-[0-9]+-[0-9]+' -printf '%T@ %p\n' | sort -rn | cut -d' ' -f2)

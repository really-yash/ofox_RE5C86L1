#!/usr/bin/env bash
set -euo pipefail
cd /tmp
git clone https://gitlab.com/OrangeFox/sync.git fox-sync
cd fox-sync
git checkout d13bd8f021bb3c5223fc354e9e623dd01619f380
[[ "$SYNC_JOBS" =~ ^[1-9][0-9]*$ ]]
sed -i -e "s/ -j4 --no-clone-bundle/ -j$SYNC_JOBS --retry-fetches=2 --no-clone-bundle/" \
    -e 's/git clone \$URL/git clone --depth=1 $URL/g' orangefox_sync.sh
grep -F "repo sync --force-sync -c -j$SYNC_JOBS " orangefox_sync.sh
./orangefox_sync.sh --branch 14.1 --path "$HOME/fox"
cd "$HOME/fox"
# Projects have been checked out. No further repo operations on this VM.
rm -rf .repo/project-objects .repo/projects
df -h .

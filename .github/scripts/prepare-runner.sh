#!/usr/bin/env bash
set -euo pipefail

# Run only on the disposable GitHub VM. Sync peaked around 62 GiB on 14.1.
[[ ${RUNNER_ENVIRONMENT:-} == github-hosted && ${RUNNER_OS:-} == Linux ]] || exit 1
cpus=$(nproc)
memory=$(awk '/^MemTotal:/{print int($2/1048576)}' /proc/meminfo)
free_space() { df -BG --output=avail / | tail -1 | tr -dc '0-9'; }
start_space=$(free_space)
echo "Runner: $cpus CPUs, $memory GiB RAM, $start_space GiB available"

# The build brings its own SDK. Overlap selective cleanup with apt, and avoid
# walking the whole tool cache on larger machines.
(
    if (( start_space < 98 )); then
        sudo rm -rf /usr/local/lib/android /usr/share/dotnet
    fi
    if (( start_space < 70 )); then
        sudo rm -rf /usr/local/.ghcup /opt/ghc /opt/hostedtoolcache /opt/az \
            /usr/lib/google-cloud-sdk /usr/lib/llvm-* /usr/share/swift \
            "$HOME/.rustup" "$HOME/.cargo"
        sudo docker system prune --all --force >/dev/null
    fi
) &
cleanup_pid=$!

sudo apt-get update -qq -y
sudo apt-get install -qq -y --no-install-recommends git gnupg flex bison build-essential zip curl \
    zlib1g-dev gcc-multilib g++-multilib libc6-dev-i386 lib32z1-dev libxml2-utils xsltproc \
    unzip python3 python-is-python3 rsync bc gperf libssl-dev libncurses-dev lz4 cpio \
    liblzma-dev optipng ccache zstd
wait "$cleanup_pid"

swap_kib=$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)
if (( swap_kib < 8388608 && $(free_space) >= 81 )); then
    extra_mib=$((8192 - swap_kib / 1024))
    sudo install -m 600 /dev/null /swapfile-ofox
    sudo fallocate -l "${extra_mib}M" /swapfile-ofox
    sudo mkswap /swapfile-ofox
    sudo swapon /swapfile-ofox
fi
df -h /
free -h

# Network downloads can overlap. Limit simultaneous compilers by RAM.
sync_jobs=$((cpus * 3))
(( sync_jobs <= 12 )) || sync_jobs=12
# Keep the Actions agent responsive during concurrent compiler and linker jobs.
jobs=$cpus
(( jobs <= 4 )) || jobs=4
(( jobs <= memory / 3 )) || jobs=$((memory / 3))
(( jobs >= 1 )) || jobs=1
echo "Sync concurrency $sync_jobs, compiler concurrency $jobs"
{
    echo "SYNC_JOBS=$sync_jobs"
    echo "OFOX_BUILD_JOBS=$jobs"
    echo "NINJA_HIGHMEM_NUM_JOBS=1"
    echo "CCACHE_DIR=$HOME/fox/out/ccache"
} >> "$GITHUB_ENV"

curl -fsSL --retry 3 https://storage.googleapis.com/git-repo-downloads/repo -o /tmp/repo
sudo install /tmp/repo /usr/local/bin/repo
git config --global user.name 'Recovery Builder'
git config --global user.email 'builder@example.invalid'
git config --global color.ui false
python3 tools/verify.py

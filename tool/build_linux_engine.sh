#!/usr/bin/env bash
# Builds patched libflutter_linux_gtk.so archives (debug/profile/release) for
# one Linux architecture using tool/flutter_patches/.
set -euo pipefail

arch="${1:?usage: build_linux_engine.sh <x64|arm64> <out_dir> [flutter_version]}"
dist="${2:?usage: build_linux_engine.sh <x64|arm64> <out_dir> [flutter_version]}"
version="${3:-}"
root=$(cd "$(dirname "$0")/.." && pwd)

if [ -z "$version" ]; then
  version=$(sed -n 's/^[[:space:]]*flutter-version:[[:space:]]*//p' \
    "$root/.github/actions/setup-flutter/action.yml")
fi

work="${RUNNER_TEMP:-$root/build}/flutter-linux-engine"
engine="$work/src-root"

if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  sudo rm -rf \
    /usr/local/lib/android \
    /usr/share/dotnet \
    /opt/ghc \
    /usr/local/share/boost \
    /usr/share/swift \
    /opt/microsoft \
    /opt/hostedtoolcache/CodeQL \
    /opt/hostedtoolcache/go \
    /opt/hostedtoolcache/Ruby \
    /opt/hostedtoolcache/PyPy || true
  sudo apt-get clean || true
  sudo rm -rf /var/lib/apt/lists/* || true
  docker system prune -af --volumes || true
  sudo swapoff -a || true
  sudo rm -f /mnt/swapfile || true
  git config --global user.name "yukari-engine-ci"
  git config --global user.email "yukari-engine-ci@users.noreply.github.com"
fi

mkdir -p "$work" "$dist"
if ! command -v gclient >/dev/null 2>&1; then
  rm -rf "$work/depot_tools"
  git clone --depth 1 https://chromium.googlesource.com/chromium/tools/depot_tools.git \
    "$work/depot_tools"
  bash "$work/depot_tools/ensure_bootstrap"
  export PATH="$work/depot_tools:$PATH"
fi
export DEPOT_TOOLS_UPDATE=0

rm -rf "$engine"
git clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$engine"
for patch in $(LC_ALL=C ls "$root"/tool/flutter_patches/*.patch | sort); do
  git -C "$engine" apply "$patch"
done

cat > "$engine/.gclient" <<'EOF'
solutions = [
  {
    "custom_deps": {},
    "deps_file": "DEPS",
    "managed": False,
    "name": ".",
    "safesync_url": "",
    "url": "https://github.com/flutter/flutter.git",
    "custom_vars": {
      "download_android_deps": False,
      "download_fuchsia_deps": False,
      "download_windows_deps": False,
      "download_emsdk": False,
      "download_esbuild": False,
      "setup_githooks": False,
      "checkout_llvm": False,
    },
  },
]
EOF

(cd "$engine" && gclient sync --no-history)

cd "$engine/engine/src"
extra_gn_args=()
if [ "$arch" = "arm64" ]; then
  extra_gn_args=(--target-os=linux --linux-cpu=arm64)
fi

for mode in debug profile release; do
  out_dir="host_${mode}_desktop"
  ./flutter/tools/gn \
    --runtime-mode "$mode" \
    --enable-fontconfig \
    --prebuilt-dart-sdk \
    --no-lto \
    --no-build-embedder-examples \
    --stripped \
    --target-dir "$out_dir" \
    "${extra_gn_args[@]}"
  ninja -C "out/$out_dir" flutter/shell/platform/linux:flutter_linux_gtk
  gzip -9nc "out/$out_dir/libflutter_linux_gtk.so" > \
    "$dist/flutter-linux-${arch}-${mode}-libflutter_linux_gtk.so.gz"
  rm -rf "out/$out_dir"
done

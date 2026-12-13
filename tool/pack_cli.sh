#!/usr/bin/env bash
# Packages standalone yukari-cli for Linux as a portable .tar.gz archive (with
# install.sh) and native .deb, .rpm, and pacman packages. Run from anywhere in
# the repo root.
#
# Pass --tarball-only to build only the portable .tar.gz archive.
set -euo pipefail
export LC_ALL=C

tarball_only=false
if [[ ${1:-} == "--tarball-only" ]]; then
  tarball_only=true
elif [[ $# -gt 0 ]]; then
  echo "usage: $0 [--tarball-only]" >&2
  exit 64
fi

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

case $(uname -m) in
  x86_64 | amd64)
    dart_arch=x64
    deb_arch=amd64
    rpm_arch=x86_64
    pacman_arch=x86_64
    ;;
  aarch64 | arm64)
    dart_arch=arm64
    deb_arch=arm64
    rpm_arch=aarch64
    pacman_arch=aarch64
    ;;
  *)
    echo "error: unsupported Linux architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

version=$(sed -n 's/^version: \([^+]*\).*/\1/p' pubspec.yaml)
[[ -n $version ]] || version=$(sed -n 's/^version: \([^+]*\).*/\1/p' packages/yukari_cli/pubspec.yaml)
[[ -n $version ]] || { echo "error: no version found in pubspec.yaml" >&2; exit 1; }

work=$root/build/cli-package
out=$root/build/cli-packages
rm -rf "$work" "$out"
mkdir -p "$work/build" "$out"

(cd packages/yukari_cli && dart build cli --target bin/yukari_cli.dart \
  --target-os linux --target-arch "$dart_arch" --output "$work/build")

bundle=$work/build/bundle
[[ -f $bundle/bin/yukari_cli ]] || { echo "error: $bundle/bin/yukari_cli missing" >&2; exit 1; }

stage_tree() {
  local prefix_dir=$1
  mkdir -p "$prefix_dir/lib/yukari-cli/bin" "$prefix_dir/lib/yukari-cli/lib" \
    "$prefix_dir/bin" "$prefix_dir/share/yukari-cli"
  cp "$bundle/bin/yukari_cli" "$prefix_dir/lib/yukari-cli/bin/yukari_cli"
  chmod 755 "$prefix_dir/lib/yukari-cli/bin/yukari_cli"
  cp "$bundle"/lib/*dartaot* "$prefix_dir/lib/yukari-cli/lib/"
  ln -s ../lib/yukari-cli/bin/yukari_cli "$prefix_dir/bin/yukari-cli"
  cp packages/yukari_cli/packaging/post_install.txt "$prefix_dir/share/yukari-cli/post_install.txt"
  cp packages/yukari_cli/README.md "$prefix_dir/share/yukari-cli/README.md"
}

# Portable tarball with user-local install.sh
tar_root=$work/tarball/yukari-cli-$version-linux-$dart_arch
stage_tree "$tar_root"
cat > "$tar_root/install.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
prefix=${PREFIX:-$HOME/.local}
mkdir -p "$prefix/bin" "$prefix/lib/yukari-cli" "$prefix/share/yukari-cli"
rm -rf "$prefix/lib/yukari-cli"
cp -a "$src/lib/yukari-cli" "$prefix/lib/yukari-cli"
cp -a "$src/share/yukari-cli/." "$prefix/share/yukari-cli/"
ln -sf ../lib/yukari-cli/bin/yukari_cli "$prefix/bin/yukari-cli"
echo ""
cat "$prefix/share/yukari-cli/post_install.txt"
case ":$PATH:" in
  *":$prefix/bin:"*) ;;
  *)
    echo ""
    echo "Note: add $prefix/bin to your PATH to run yukari-cli directly."
    ;;
esac
EOF
chmod 755 "$tar_root/install.sh"
tar -C "$work/tarball" -czf "$out/yukari-cli-$version-linux-$dart_arch.tar.gz" \
  "yukari-cli-$version-linux-$dart_arch"

if [[ $tarball_only == true ]]; then
  ls -l "$out"
  exit 0
fi

usr=$work/usr
stage_tree "$usr"

# .deb
mkdir -p "$work/deb/DEBIAN"
cp -a "$usr" "$work/deb/"
cat > "$work/deb/DEBIAN/control" <<EOF
Package: yukari-cli
Version: $version
Architecture: $deb_arch
Maintainer: top.simonshiki
Installed-Size: $(du -sk "$usr" | cut -f1)
Section: net
Priority: optional
Depends: libc6
License: AGPL-3.0-only
Description: User-space CLI and MCP server for Yukari
 Standalone command-line tool and MCP stdio server for managing Yukari
 (EasyTier) mesh networks alongside or independently of the Yukari GUI.
EOF
cat > "$work/deb/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ -f /usr/share/yukari-cli/post_install.txt ]; then
  echo ""
  cat /usr/share/yukari-cli/post_install.txt
fi
EOF
chmod 755 "$work/deb/DEBIAN/postinst"
dpkg-deb --build --root-owner-group "$work/deb" "$out/yukari-cli_${version}_${deb_arch}.deb"

# .rpm
cat > "$work/yukari-cli.spec" <<EOF
%global debug_package %{nil}
Name: yukari-cli
Version: $version
Release: 1
Summary: User-space CLI and MCP server for Yukari
License: AGPL-3.0-only
BuildArch: $rpm_arch

%description
Standalone command-line tool and MCP stdio server for managing Yukari
(EasyTier) mesh networks.

%install
mkdir -p %{buildroot}
cp -a "$usr" %{buildroot}/

%post
if [ -f /usr/share/yukari-cli/post_install.txt ]; then
  echo ""
  cat /usr/share/yukari-cli/post_install.txt
fi

%files
/usr/bin/yukari-cli
/usr/lib/yukari-cli
/usr/share/yukari-cli
EOF
mkdir -p "$work/rpmbuild"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
rpmbuild -bb "$work/yukari-cli.spec" --define "_topdir $work/rpmbuild"
mv "$work/rpmbuild/RPMS/$rpm_arch/"*.rpm "$out/"

# pacman .pkg.tar.xz
pac=$work/pacman
mkdir -p "$pac"
cp -a "$usr" "$pac/"
cat > "$pac/.PKGINFO" <<EOF
pkgname = yukari-cli
pkgbase = yukari-cli
pkgver = $version-1
pkgdesc = User-space CLI and MCP server for Yukari
url = https://github.com/SimonShiki/yukari
builddate = $(date +%s)
packager = top.simonshiki
size = $(du -sb "$usr" | cut -f1)
arch = $pacman_arch
license = AGPL-3.0-only
EOF
cat > "$pac/.INSTALL" <<'EOF'
post_install() {
  if [ -f /usr/share/yukari-cli/post_install.txt ]; then
    echo ""
    cat /usr/share/yukari-cli/post_install.txt
  fi
}
post_upgrade() {
  post_install
}
EOF
owner=(--uid 0 --gid 0 --uname root --gname root)
(cd "$pac" && bsdtar -czf .MTREE --format=mtree "${owner[@]}" \
  --options='!all,use-set,type,uid,gid,mode,time,size,md5,sha256,link' .PKGINFO .INSTALL usr)
(cd "$pac" && bsdtar -cf - "${owner[@]}" .PKGINFO .INSTALL .MTREE usr |
  xz -c > "$out/yukari-cli-$version-1-$pacman_arch.pkg.tar.xz")

ls -l "$out"

#!/usr/bin/env sh
# Yukari Linux installer shim.
# Detects the Linux distribution and CPU architecture, downloads the matching
# release package (.deb, .rpm, or .pkg.tar.xz), verifies its SHA-256 digest,
# asks for confirmation, and installs it with the system package manager.

set -eu

GITHUB_LATEST_API="https://api.github.com/repos/SimonShiki/yukari/releases/latest"
SITE_UPDATES_URL="${YUKARI_SITE_URL:-https://yukari.simonshiki.top}/updates.json"
RELEASES_PAGE_URL="https://github.com/SimonShiki/yukari/releases"
CN_GITHUB_PROXY="https://gh-proxy.org/"

say() {
    printf '%s\n' "$*"
}

err() {
    printf 'error: %s\n' "$*" >&2
}

die() {
    err "$*"
    exit 1
}

need_cmd() {
    command -v "$1" >/dev/null 2>&1
}

fetch_text() {
    url=$1
    if need_cmd curl; then
        curl -fsSL --connect-timeout 6 --max-time 20 \
            -H "Accept: application/vnd.github+json" \
            "$url"
    elif need_cmd wget; then
        wget -qO- --timeout=15 \
            --header="Accept: application/vnd.github+json" \
            "$url"
    else
        die "curl or wget is required to download Yukari"
    fi
}

download_file() {
    url=$1
    dest=$2
    if need_cmd curl; then
        curl -fL --connect-timeout 8 --progress-bar -o "$dest" "$url"
    elif need_cmd wget; then
        wget -O "$dest" --timeout=20 "$url"
    else
        die "curl or wget is required to download Yukari"
    fi
}

sha256_of() {
    file=$1
    if need_cmd sha256sum; then
        sha256sum "$file" | awk '{ print tolower($1) }'
    elif need_cmd shasum; then
        shasum -a 256 "$file" | awk '{ print tolower($1) }'
    else
        printf ''
    fi
}

detect_arch() {
    machine=$(uname -m)
    case "$machine" in
        x86_64 | amd64)
            ARCH_KEY="x64"
            ARCH_REGEX="(amd64|x86_64)"
            ;;
        aarch64 | arm64)
            ARCH_KEY="arm64"
            ARCH_REGEX="(arm64|aarch64)"
            ;;
        *)
            die "unsupported Linux architecture: $machine (supported: x86_64, aarch64)"
            ;;
    esac
}

read_os_release() {
    OS_ID=""
    OS_ID_LIKE=""
    OS_PRETTY="Linux"
    os_release_file=""
    if [ -r /etc/os-release ]; then
        os_release_file="/etc/os-release"
    elif [ -r /usr/lib/os-release ]; then
        os_release_file="/usr/lib/os-release"
    fi

    if [ -n "$os_release_file" ]; then
        OS_ID=$(awk '/^ID=/ { sub(/^ID=/, ""); gsub(/^["'\'']|["'\'']$/, ""); print tolower($0); exit }' "$os_release_file")
        OS_ID_LIKE=$(awk '/^ID_LIKE=/ { sub(/^ID_LIKE=/, ""); gsub(/^["'\'']|["'\'']$/, ""); print tolower($0); exit }' "$os_release_file")
        pretty=$(awk '/^PRETTY_NAME=/ { sub(/^PRETTY_NAME=/, ""); gsub(/^["'\'']|["'\'']$/, ""); print $0; exit }' "$os_release_file")
        if [ -n "$pretty" ]; then
            OS_PRETTY="$pretty"
        elif [ -n "$OS_ID" ]; then
            OS_PRETTY="$OS_ID"
        fi
    fi
}

has_token_in() {
    haystack=" $1 "
    shift
    for needle in "$@"; do
        case "$haystack" in
            *" $needle "*) return 0 ;;
        esac
    done
    return 1
}

detect_distro_format() {
    PKG_FORMAT=""
    PKG_MGR=""

    tokens="$OS_ID $OS_ID_LIKE"

    if has_token_in "$tokens" debian ubuntu linuxmint pop kali raspbian elementary zorin neon mx deepin devuan; then
        PKG_FORMAT="deb"
    elif has_token_in "$tokens" fedora rhel centos rocky almalinux ol opensuse opensuse-tumbleweed opensuse-leap suse sles nobara bazzite mageia; then
        PKG_FORMAT="rpm"
    elif has_token_in "$tokens" arch manjaro endeavouros cachyos garuda artix steamos; then
        PKG_FORMAT="pacman"
    else
        # Fallback to available package manager when os-release is custom/unknown.
        if need_cmd apt-get && need_cmd dpkg; then
            PKG_FORMAT="deb"
        elif need_cmd dnf || need_cmd zypper || need_cmd yum || need_cmd rpm-ostree; then
            PKG_FORMAT="rpm"
        elif need_cmd pacman; then
            PKG_FORMAT="pacman"
        fi
    fi

    case "$PKG_FORMAT" in
        deb)
            if need_cmd apt-get; then
                PKG_MGR="apt-get"
            elif need_cmd apt; then
                PKG_MGR="apt"
            else
                die "detected a Debian/Ubuntu system, but neither apt-get nor apt was found"
            fi
            PKG_EXT_REGEX='[.]deb$'
            ;;
        rpm)
            if [ -e /run/ostree-booted ] && need_cmd rpm-ostree; then
                PKG_MGR="rpm-ostree"
            elif need_cmd dnf; then
                PKG_MGR="dnf"
            elif need_cmd zypper; then
                PKG_MGR="zypper"
            elif need_cmd yum; then
                PKG_MGR="yum"
            elif need_cmd rpm; then
                PKG_MGR="rpm"
            else
                die "detected an RPM-based system, but dnf, zypper, yum, and rpm were not found"
            fi
            PKG_EXT_REGEX='[.]rpm$'
            ;;
        pacman)
            if need_cmd pacman; then
                PKG_MGR="pacman"
            else
                die "detected an Arch-based system, but pacman was not found"
            fi
            PKG_EXT_REGEX='[.]pkg[.]tar[.]xz$'
            ;;
        *)
            die "could not determine a supported package format (.deb, .rpm, or .pkg.tar.xz) for $OS_PRETTY. Download manually from $RELEASES_PAGE_URL"
            ;;
    esac
}

detect_elevation() {
    ELEVATE=""
    if [ "$(id -u)" -eq 0 ]; then
        return 0
    fi
    if [ "$PKG_MGR" = "rpm-ostree" ]; then
        # rpm-ostree handles polkit authorization directly when unprivileged.
        return 0
    fi
    if need_cmd sudo; then
        ELEVATE="sudo"
    elif need_cmd doas; then
        ELEVATE="doas"
    elif need_cmd pkexec; then
        ELEVATE="pkexec"
    else
        die "root privileges are required to install packages, but sudo, doas, and pkexec were not found. Re-run as root."
    fi
}

parse_release_with_python() {
    json_file=$1
    source_kind=$2
    python3 - "$json_file" "$source_kind" "$ARCH_REGEX" "$PKG_EXT_REGEX" <<'PY'
import json
import re
import sys

json_path, source_kind, arch_re, ext_re = sys.argv[1:5]
with open(json_path, "r", encoding="utf-8") as fh:
    data = json.load(fh)

if source_kind == "updates":
    release = (data.get("channels") or {}).get("stable")
    if not release:
        sys.exit(1)
    version = release.get("version") or release.get("tagName") or ""
    assets = release.get("assets") or []
    url_key = "url"
else:
    version = data.get("tag_name") or data.get("name") or ""
    assets = data.get("assets") or []
    url_key = "browser_download_url"

prefix_re = re.compile(r"^yukari[-_]\d", re.IGNORECASE)
arch_pat = re.compile(r"[-_.]" + arch_re + r"(?=[-_ .])", re.IGNORECASE)
ext_pat = re.compile(ext_re, re.IGNORECASE)

for asset in assets:
    name = asset.get("name") or ""
    url = asset.get(url_key) or ""
    if not name or not url:
        continue
    if prefix_re.search(name) and arch_pat.search(name) and ext_pat.search(name):
        digest = asset.get("digest") or ""
        if digest.startswith("sha256:"):
            digest = digest[len("sha256:"):]
        print(f"{version}\t{name}\t{url}\t{digest.lower()}")
        sys.exit(0)

sys.exit(1)
PY
}

parse_release_with_awk() {
    json_file=$1
    source_kind=$2
    awk -v kind="$source_kind" -v arch_re="$ARCH_REGEX" -v ext_re="$PKG_EXT_REGEX" '
    function emit_if_match(name, url, digest, ver) {
        if (name == "" || url == "") return 0
        if (tolower(name) ~ /^yukari[-_][0-9]/ && tolower(name) ~ ("[-_.]" arch_re "[-_.]") && tolower(name) ~ ext_re) {
            sub(/^sha256:/, "", digest)
            printf "%s\t%s\t%s\t%s\n", ver, name, url, tolower(digest)
            return 1
        }
        return 0
    }
    {
        line = $0
        while (length(line) > 0) {
            if (match(line, /^[[:space:],:]+/)) {
                line = substr(line, RLENGTH + 1)
                continue
            }

            if (kind == "updates") {
                if (!in_stable && match(line, /^"stable"[[:space:]]*:/)) {
                    in_stable = 1
                    line = substr(line, RLENGTH + 1)
                    continue
                }
                if (in_stable && match(line, /^"canary"[[:space:]]*:/)) {
                    exit(found ? 0 : 1)
                }
            }

            if ((kind != "updates" || in_stable) && match(line, /^"assets"[[:space:]]*:[[:space:]]*\[/)) {
                in_assets = 1
                asset_depth = depth + 1
                line = substr(line, RLENGTH + 1)
                continue
            }

            if (match(line, /^"([^"\\]|\\.)*"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"/)) {
                pair = substr(line, 1, RLENGTH)
                line = substr(line, RLENGTH + 1)
                if (kind == "updates" && !in_stable) continue
                colon = index(pair, ":")
                k = substr(pair, 1, colon - 1)
                v = substr(pair, colon + 1)
                gsub(/^[[:space:]]*"|"[[:space:]]*$/, "", k)
                gsub(/^[[:space:]]*"|"[[:space:]]*$/, "", v)
                if ((k == "tag_name" || (kind == "updates" && k == "version")) && version == "") {
                    version = v
                } else if (in_assets && depth == asset_depth) {
                    if (k == "name") cur_name = v
                    else if (k == "browser_download_url" || k == "url") cur_url = v
                    else if (k == "digest") cur_digest = v
                }
                continue
            }

            if (match(line, /^"([^"\\]|\\.)*"/)) {
                line = substr(line, RLENGTH + 1)
                continue
            }

            c = substr(line, 1, 1)
            line = substr(line, 2)
            if (c == "{") {
                depth++
                if (in_assets && depth == asset_depth) {
                    cur_name = ""
                    cur_url = ""
                    cur_digest = ""
                }
            } else if (c == "}") {
                if (in_assets && depth == asset_depth) {
                    if (emit_if_match(cur_name, cur_url, cur_digest, version)) {
                        found = 1
                        exit 0
                    }
                    cur_name = ""
                    cur_url = ""
                    cur_digest = ""
                }
                depth--
            } else if (c == "]" && in_assets && depth < asset_depth) {
                in_assets = 0
            }
        }
    }
    END {
        if (!found) exit 1
    }
    ' "$json_file"
}

resolve_release() {
    json_tmp="$TMPDIR_YUKARI/release.json"
    parsed=""

    if fetch_text "$GITHUB_LATEST_API" >"$json_tmp" 2>/dev/null; then
        if need_cmd python3; then
            parsed=$(parse_release_with_python "$json_tmp" "github" || true)
        fi
        if [ -z "$parsed" ]; then
            parsed=$(parse_release_with_awk "$json_tmp" "github" || true)
        fi
    fi

    if [ -z "$parsed" ]; then
        if fetch_text "$SITE_UPDATES_URL" >"$json_tmp" 2>/dev/null; then
            if need_cmd python3; then
                parsed=$(parse_release_with_python "$json_tmp" "updates" || true)
            fi
            if [ -z "$parsed" ]; then
                parsed=$(parse_release_with_awk "$json_tmp" "updates" || true)
            fi
        fi
    fi

    [ -n "$parsed" ] || die "could not resolve a matching Linux package ($PKG_FORMAT / $ARCH_KEY) from $GITHUB_LATEST_API or $SITE_UPDATES_URL. Download manually from $RELEASES_PAGE_URL"

    IFS='	' read -r REL_VERSION ASSET_NAME ASSET_URL ASSET_SHA256 <<EOF
$parsed
EOF
    [ -n "$ASSET_NAME" ] && [ -n "$ASSET_URL" ] || die "incomplete release metadata received"
}

format_install_command() {
    target=$1
    case "$PKG_MGR" in
        apt-get)
            printf '%s' "${ELEVATE:+$ELEVATE }apt-get install -y $target"
            ;;
        apt)
            printf '%s' "${ELEVATE:+$ELEVATE }apt install -y $target"
            ;;
        dnf)
            printf '%s' "${ELEVATE:+$ELEVATE }dnf install -y $target"
            ;;
        zypper)
            printf '%s' "${ELEVATE:+$ELEVATE }zypper --non-interactive --no-gpg-checks install $target"
            ;;
        yum)
            printf '%s' "${ELEVATE:+$ELEVATE }yum install -y $target"
            ;;
        rpm-ostree)
            printf '%s' "rpm-ostree install $target"
            ;;
        rpm)
            printf '%s' "${ELEVATE:+$ELEVATE }rpm -Uvh $target"
            ;;
        pacman)
            printf '%s' "${ELEVATE:+$ELEVATE }pacman -U --noconfirm $target"
            ;;
    esac
}

run_as_privileged() {
    if [ -n "$ELEVATE" ]; then
        if [ ! -t 0 ] && [ -r /dev/tty ]; then
            "$ELEVATE" "$@" </dev/tty
        else
            "$ELEVATE" "$@"
        fi
    else
        "$@"
    fi
}

run_install() {
    pkg_file=$1
    case "$PKG_MGR" in
        apt-get)
            run_as_privileged apt-get install -y "$pkg_file"
            ;;
        apt)
            run_as_privileged apt install -y "$pkg_file"
            ;;
        dnf)
            run_as_privileged dnf install -y "$pkg_file"
            ;;
        zypper)
            run_as_privileged zypper --non-interactive --no-gpg-checks install "$pkg_file"
            ;;
        yum)
            run_as_privileged yum install -y "$pkg_file"
            ;;
        rpm-ostree)
            rpm-ostree install "$pkg_file"
            ;;
        rpm)
            run_as_privileged rpm -Uvh "$pkg_file"
            ;;
        pacman)
            run_as_privileged pacman -U --noconfirm "$pkg_file"
            ;;
    esac
}

confirm_action() {
    prompt=$1
    if [ -t 0 ]; then
        printf '%s' "$prompt"
        read -r reply || return 1
    elif [ -r /dev/tty ]; then
        printf '%s' "$prompt" >/dev/tty
        read -r reply </dev/tty || return 1
    else
        die "interactive terminal is required for confirmation (no TTY found)"
    fi

    case "$reply" in
        [yY] | [yY][eE][sS]) return 0 ;;
        *) return 1 ;;
    esac
}

main() {
    [ "$(uname -s)" = "Linux" ] || die "this installer is for Linux only (detected: $(uname -s))"

    detect_arch
    read_os_release
    detect_distro_format
    detect_elevation

    TMPDIR_YUKARI=$(mktemp -d "${TMPDIR:-/tmp}/yukari-install.XXXXXX")
    trap 'rm -rf "$TMPDIR_YUKARI"' EXIT INT TERM

    say "Checking latest Yukari release..."
    resolve_release

    pkg_path="$TMPDIR_YUKARI/$ASSET_NAME"
    install_cmd=$(format_install_command "$pkg_path")

    say ""
    say "Yukari Linux Installer"
    say "  Distribution : $OS_PRETTY"
    say "  Architecture : $ARCH_KEY"
    say "  Version      : ${REL_VERSION:-latest}"
    say "  Package      : $ASSET_NAME"
    say "  Download URL : $ASSET_URL"
    if [ -n "$ASSET_SHA256" ]; then
        say "  SHA-256      : $ASSET_SHA256"
    fi
    say "  Install cmd  : $install_cmd"
    say ""

    if ! confirm_action "Proceed with download and installation? [y/N] "; then
        say "Installation cancelled."
        exit 1
    fi

    say ""
    say "Downloading $ASSET_NAME..."
    if ! download_file "$ASSET_URL" "$pkg_path"; then
        case "$ASSET_URL" in
            https://github.com/*)
                mirror_url="${CN_GITHUB_PROXY}${ASSET_URL}"
                say "Direct download failed, retrying via mirror: $mirror_url"
                download_file "$mirror_url" "$pkg_path" || die "failed to download $ASSET_NAME"
                ;;
            *)
                die "failed to download $ASSET_NAME"
                ;;
        esac
    fi

    if [ -n "$ASSET_SHA256" ]; then
        actual_sha256=$(sha256_of "$pkg_path")
        if [ -z "$actual_sha256" ]; then
            say "Warning: sha256sum/shasum not found; skipping checksum verification."
        elif [ "$actual_sha256" != "$ASSET_SHA256" ]; then
            die "SHA-256 mismatch for $ASSET_NAME (expected $ASSET_SHA256, got $actual_sha256)"
        else
            say "SHA-256 verified."
        fi
    fi

    say ""
    say "Installing $ASSET_NAME..."
    run_install "$pkg_path"

    say ""
    say "Yukari has been installed!"
    if [ "$PKG_MGR" = "rpm-ostree" ]; then
        say "Note: reboot your system to apply the rpm-ostree deployment."
    fi
}

main "$@"

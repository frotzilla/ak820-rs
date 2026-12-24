#!/bin/sh
# Build and install ak820 for the current user (no root needed).
# Run from the source tree it builds with cargo; run from an unpacked release archive
# (ak820 and ak820-gui next to this script) it installs the prebuilt binaries.
#   binaries  -> ~/.local/bin
#   launcher  -> ~/.local/share/applications/ak820.desktop
#   icons     -> ~/.local/share/icons/hicolor/*/apps/ak820.png
# Options:
#   --udev       also install the udev rule (asks for the sudo password)
#   --hid-bpf    build and install only the HID-BPF fix that lets F13-F24 work on the
#                wired AK820 Pro on Linux (needs udev-hid-bpf, clang and the udev-hid-bpf
#                headers, see udev/hid-bpf/README.md; asks for the sudo password)
#   --uninstall  remove everything installed by this script (including the HID-BPF fix)
set -eu
START_DIR=$(pwd)
cd "$(dirname "$0")"

BIN="${XDG_BIN_HOME:-$HOME/.local/bin}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
APPS="$DATA/applications"
ICONS="$DATA/icons/hicolor"
SIZES="32 48 64 128 256"

refresh() {
    command -v update-desktop-database >/dev/null && update-desktop-database -q "$APPS" || true
    command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$ICONS" || true
    command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
}

if [ "${1:-}" = "--hid-bpf" ]; then
    # Built from udev/hid-bpf/0010-Ajazz__AK820-Pro.bpf.c every time: no prebuilt binary
    # is shipped. The headers come from a udev-hid-bpf source checkout (UDEV_HID_BPF_SRC).
    if ! command -v udev-hid-bpf >/dev/null; then
        echo "udev-hid-bpf is not installed (Arch: pacman -S udev-hid-bpf; see udev/hid-bpf/README.md)." >&2
        exit 1
    fi
    for tool in clang llvm-strip; do
        if ! command -v "$tool" >/dev/null; then
            echo "$tool is needed to build the HID-BPF fix (Arch: pacman -S clang llvm)." >&2
            exit 1
        fi
    done
    if [ ! -f /usr/include/bpf/bpf_tracing.h ]; then
        echo "libbpf headers are missing (Arch: pacman -S libbpf; Debian/Ubuntu: apt install libbpf-dev)." >&2
        exit 1
    fi
    case "${UDEV_HID_BPF_SRC:-}" in
        "" | /*) ;;
        *) UDEV_HID_BPF_SRC="$START_DIR/$UDEV_HID_BPF_SRC" ;;
    esac
    HDRS="${UDEV_HID_BPF_SRC:-}/src/bpf"
    if [ -z "${UDEV_HID_BPF_SRC:-}" ] || [ ! -f "$HDRS/hid_bpf.h" ] || [ ! -f "$HDRS/vmlinux.h" ]; then
        echo "The udev-hid-bpf headers are needed to build the HID-BPF fix. Get them with:" >&2
        echo "  git clone --depth 1 https://gitlab.freedesktop.org/libevdev/udev-hid-bpf.git ~/src/udev-hid-bpf" >&2
        echo "then run:  UDEV_HID_BPF_SRC=~/src/udev-hid-bpf ./install.sh --hid-bpf" >&2
        exit 1
    fi
    BUILD=$(mktemp -d)
    trap 'rm -rf "$BUILD"' EXIT
    OBJ="$BUILD/0010-Ajazz__AK820-Pro.bpf.o"
    clang -std=gnu11 -fno-stack-protector -fms-extensions -Wno-microsoft-anon-tag \
        -target bpf -O2 -g -I "$HDRS" -c udev/hid-bpf/0010-Ajazz__AK820-Pro.bpf.c -o "$OBJ"
    llvm-strip -g "$OBJ"
    sudo udev-hid-bpf install --force "$OBJ"
    sudo udevadm control --reload
    sudo udevadm trigger --action=add --subsystem-match=hid
    echo "HID-BPF fix installed. If F13-F24 still do nothing, unplug and replug the keyboard."
    exit 0
fi

if [ "${1:-}" = "--uninstall" ]; then
    if [ -e /etc/udev-hid-bpf/0010-Ajazz__AK820-Pro.bpf.o ]; then
        sudo rm -f /etc/udev-hid-bpf/0010-Ajazz__AK820-Pro.bpf.o /etc/udev/rules.d/99-hid-bpf-0010-Ajazz__AK820-Pro.rules
        sudo udevadm control --reload
        echo "HID-BPF fix removed (unplug and replug the keyboard)."
    fi
    rm -f "$BIN/ak820" "$BIN/ak820-gui" "$APPS/ak820.desktop"
    for s in $SIZES; do rm -f "$ICONS/${s}x${s}/apps/ak820.png"; done
    rm -f "$ICONS/512x512/apps/ak820.png"
    refresh
    echo "ak820 removed."
    exit 0
fi

if [ -f Cargo.toml ]; then
    cargo build --release
    SRC=target/release
else
    SRC=.
fi

install -Dm755 "$SRC/ak820" "$BIN/ak820"
install -Dm755 "$SRC/ak820-gui" "$BIN/ak820-gui"
for s in $SIZES; do
    install -Dm644 "assets/icon-$s.png" "$ICONS/${s}x${s}/apps/ak820.png"
done
install -Dm644 assets/icon.png "$ICONS/512x512/apps/ak820.png"
mkdir -p "$APPS"
sed "s|^Exec=.*|Exec=$BIN/ak820-gui|" packaging/linux/ak820.desktop > "$APPS/ak820.desktop.tmp"
install -Dm644 "$APPS/ak820.desktop.tmp" "$APPS/ak820.desktop"
rm -f "$APPS/ak820.desktop.tmp"
refresh

if [ "${1:-}" = "--udev" ]; then
    sudo install -Dm644 udev/70-ajazz-ak820.rules /etc/udev/rules.d/70-ajazz-ak820.rules
    sudo udevadm control --reload
    sudo udevadm trigger --subsystem-match=hidraw
fi

echo "Installed: $BIN/ak820, $BIN/ak820-gui and the \"AK820 Pro\" launcher."
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Note: $BIN is not in your PATH." ;; esac

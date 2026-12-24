# HID-BPF fix: F13-F24 on the wired AK820 Pro (Linux)

Keys remapped to **F13-F24** do nothing on Linux when the AK820 Pro is plugged in
by cable: `wev`, `evtest` and key-testing websites see no event at all.

The firmware does send them (HID usages `0x68`-`0x73`), but the wired boot
keyboard interface (`0C45:8009`, interface 0) declares its key array as
`Usage Maximum (0x65)`, and the kernel drops every usage above the declared
maximum. The 2.4G receiver (`0C45:FEFE`) and Bluetooth declare `0xFF` and work as is.

`0010-Ajazz__AK820-Pro.bpf.c` is a [HID-BPF](https://docs.kernel.org/hid/hid-bpf.html)
report descriptor fixup that changes that single byte (`2A 65 00` -> `2A FF 00`),
only on a 65-byte descriptor that matches exactly. Nothing is written to the keyboard.

## Prefer your distribution's udev-hid-bpf

This fix is also in [udev-hid-bpf](https://gitlab.freedesktop.org/libevdev/udev-hid-bpf)
itself (merged in [!266](https://gitlab.freedesktop.org/libevdev/udev-hid-bpf/-/merge_requests/266),
`src/bpf/testing/0010-Ajazz__AK820-Pro.bpf.c`). Once your distribution ships a
udev-hid-bpf release that includes it, just install that package: it loads the fix on
its own and nothing here is needed. Check with:

```sh
ls /usr/lib/firmware/hid/bpf/ | grep Ajazz
```

The copy in this directory is only a stopgap until then. If you installed it and your
package later ships the fix, you can remove this copy (see below). Leaving it is
harmless: whichever copy loads second sees the already fixed descriptor and does nothing.

## Install (stopgap)

Needs a kernel with HID-BPF (6.11+), udev-hid-bpf (Arch: `pacman -S udev-hid-bpf`),
clang, llvm, the libbpf headers (Arch: `pacman -S clang llvm libbpf`; Debian/Ubuntu:
`apt install clang llvm libbpf-dev`) and a udev-hid-bpf source checkout for its headers.
No prebuilt binary is shipped: `install.sh` builds the fix from
`0010-Ajazz__AK820-Pro.bpf.c` each time. From the repository root:

```sh
git clone --depth 1 https://gitlab.freedesktop.org/libevdev/udev-hid-bpf.git ~/src/udev-hid-bpf
UDEV_HID_BPF_SRC=~/src/udev-hid-bpf ./install.sh --hid-bpf
```

This compiles the fix in a temporary directory, then runs `udev-hid-bpf install` on
the result, which copies it to `/etc/udev-hid-bpf/` and adds a udev rule, so it is
loaded every time the keyboard is plugged in. The script stops with a message if
clang, llvm-strip, libbpf or the udev-hid-bpf headers are missing.

`./install.sh --uninstall` removes it again (with the rest of ak820), or by hand:

```sh
sudo rm /etc/udev-hid-bpf/0010-Ajazz__AK820-Pro.bpf.o /etc/udev/rules.d/99-hid-bpf-0010-Ajazz__AK820-Pro.rules
```

then unplug and replug the keyboard.

Check it works: `xxd -p /sys/bus/hid/devices/0003:0C45:8009.*/report_descriptor`
should show `2aff00` instead of `2a6500` for the first (65-byte) interface.

## Desktop notes

xkb names F13 `XF86Tools`, F14-F18 `XF86Launch5`-`9` and F21-F23
`XF86TouchpadToggle`/`On`/`Off`. KDE opens System Settings on `XF86Tools` and
desktops toggle the touchpad on F21-F23, so unbind those first if you use them.

## Building by hand

`install.sh` runs the same commands udev-hid-bpf uses for its own programs:

```sh
clang -std=gnu11 -fno-stack-protector -fms-extensions -Wno-microsoft-anon-tag \
      -target bpf -O2 -g -I ~/src/udev-hid-bpf/src/bpf \
      -c 0010-Ajazz__AK820-Pro.bpf.c -o 0010-Ajazz__AK820-Pro.bpf.o
llvm-strip -g 0010-Ajazz__AK820-Pro.bpf.o
sudo udev-hid-bpf install --force 0010-Ajazz__AK820-Pro.bpf.o
```

The result is CO-RE and does not depend on the running kernel.

## License

`0010-Ajazz__AK820-Pro.bpf.c` is dual-licensed GPL-2.0 OR MIT: the kernel only
loads HID-BPF programs with a GPL-compatible license, and MIT matches the rest of
this project. The upstream udev-hid-bpf copy of this fix is GPL-2.0 only.

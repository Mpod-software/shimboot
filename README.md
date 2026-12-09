# shimboot

> This is a fork of [ading2210/shimboot](https://github.com/ading2210/shimboot). Like the original, it's licensed under the [GNU GPL v3](LICENSE).

This boots Debian from a USB stick on a Chromebook. It starts from an RMA shim and shows its own boot menu, where you choose which system to start. The firmware is never modified.

![shimboot on a Chromebook](assets/boot.png)

## How it works

An RMA shim is a disk image that repair centers use to run diagnostics on Chromebooks. The Chromebook will boot it from USB in recovery mode. The shim's kernel is signed, but nothing checks its root partition. shimboot puts a small bootloader there, and the bootloader starts Debian from another partition on the same stick.

You're stuck with the shim's kernel, though. Suspend never works, and audio is broken on a lot of boards. The original README has a [compatibility table](https://github.com/ading2210/shimboot#device-compatibility-table) that shows what works on each board.

## Features

The boot logic is the same as in the original. I redid the screen you see and added an installer.

- A big SHIMBOOT banner in a cyan gradient, with my name under it.
- The OS menu lists every bootable partition with a number and its device path. It has a lot more room than before.
- Type `i` in the menu and the installer copies shimboot from the USB to the internal disk, so you can boot without the stick. More on that [below](#installing-to-the-internal-disk).

![The boot menu](assets/menu.png)

## Disclaimer

> [!CAUTION]
> **Use this at your own risk.** I'm not responsible for what happens to your Chromebook or your data, or for any other consequences of using this project. Flashing and installing erase whole drives. Only use it on hardware you own.
>
> The software comes with no warranty. Sections 15 and 16 of the [GPL v3](LICENSE) spell this out.

## What you need

- A Chromebook with a supported board. Find your board name on [cros.download](https://cros.download/recovery) and look for it in the compatibility table.
- A USB stick or SD card of 8 GB or more. Everything on it gets erased. Cheap USB 2.0 sticks are painfully slow.
- Developer mode turned on. Turning it on wipes the Chromebook, so back up your files first.

## Getting the image

Prebuilt images are on the [Releases](https://github.com/Mpod-software/shimboot/releases) page. If your board isn't there, build the image yourself on Linux with about 20 GB of free space:

```sh
git clone https://github.com/Mpod-software/shimboot
cd shimboot
sudo ./build_complete.sh octopus
```

Put your board name in place of `octopus`. The image ends up at `data/shimboot_octopus.bin`.

I build mine in WSL with Ubuntu 24.04. Clone the repo into your Linux home folder and not under `/mnt/c`, because the Windows drive doesn't keep Linux file permissions. Ubuntu 26.04 won't work for now. The build needs `pcregrep`, and 26.04 doesn't have that package anymore.

## Flashing the USB

Write the `.bin` to the stick with one of these. If you have a `.zip`, unzip it first.

- [balenaEtcher](https://etcher.balena.io/). Choose the file and the stick, then click Flash. This is the easiest option.
- [Rufus](https://rufus.ie/) on Windows. Select the `.bin` and click Start. If Rufus asks how to write the image, choose DD mode. If the file doesn't show up in the picker, set the file type filter to all files.
- [Chromebook Recovery Utility](https://chromewebstore.google.com/detail/chromebook-recovery-utili/pocpnlppkickgojjlmhdmidojbmbodfm), a Chrome extension. Click the gear icon, choose "Use local image" and select the `.bin`.

## Booting

1. Turn on developer mode if you haven't yet. Hold Esc and Refresh, press Power, then press Ctrl+D on the recovery screen and confirm. The Chromebook reboots, wipes itself and switches to developer mode. This takes a while.
2. Plug in the USB.
3. Hold Esc and Refresh and press Power again to enter recovery mode.
4. The Chromebook finds the shim on the stick and the shimboot menu comes up. Type the number next to `debian` and press Enter.

If the recovery screen rejects the USB, flash it again and make sure the image was built for your board.

The other menu keys also need Enter. `q` reboots, `s` opens a shell, `l` shows the license and `i` starts the installer. If Debian won't boot, type `rescue` and its number (for example `rescue 3`) to get a shell inside it instead.

## First login

Log in as `user` with the password `user`. Then grow the system partition to fill the drive:

```sh
sudo expand_rootfs
```

Change the password with `passwd` while you're at it. The root account is disabled.

## Installing to the internal disk

Type `i` in the menu. The installer shows the drive it booted from and the disks it can install to. Pick a disk by its number, then type its name (like `mmcblk0`) to confirm. A progress bar shows the copy.

This erases the internal disk completely, ChromeOS included. To get ChromeOS back later, you'll need a regular recovery USB.

Install before you run `expand_rootfs` on the USB. The installer copies every partition on the stick, and an expanded stick might not fit on the internal disk.

When it's done, unplug the stick and reboot. On the developer mode screen press Ctrl+D, and the Chromebook starts from the internal disk. Log in and run `sudo expand_rootfs` again so Debian can use the rest of the disk.

## Other questions

The [FAQ in the original README](https://github.com/ading2210/shimboot#faq) answers most of them, and nearly all of it applies to this fork too.

## Credits

shimboot was created by [ading2210](https://github.com/ading2210), and almost everything here is their work. Go give [the original repository](https://github.com/ading2210/shimboot) a star. [a1g0r1thm9](https://github.com/a1g0r1thm9) contributed the LUKS2 encryption.

Changes in this fork by Mpod-soft, 2026: the new boot screen and the disk installer.

shimboot is licensed under the GNU GPL v3, and the full text is in [LICENSE](LICENSE). This is the original copyright notice:

```
ading2210/shimboot: Boot desktop Linux from a Chrome OS RMA shim.
Copyright (C) 2025 ading2210

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program.  If not, see <https://www.gnu.org/licenses/>.
```

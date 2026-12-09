#!/bin/busybox sh
# Copyright 2015 The Chromium OS Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.
#
# To bootstrap the factory installer on rootfs. This file must be executed as
# PID=1 (exec).
# Note that this script uses the busybox shell (not bash, not dash).

#original: https://chromium.googlesource.com/chromiumos/platform/initramfs/+/refs/heads/main/factory_shim/bootstrap.sh

#set -x
set +x

rescue_mode=""

#colors for the menus. partition and disk names go through plain echo rather
#than echo -e, so these hold a literal escape character
esc="$(echo -e '\033')"
c_title="${esc}[1;37m"
c_num="${esc}[1;36m"
c_dim="${esc}[0;38;5;245m"
c_warn="${esc}[1;33m"
c_red="${esc}[1;31m"
c_green="${esc}[1;32m"
c_reset="${esc}[0m"

invoke_terminal() {
  local tty="$1"
  local title="$2"
  shift
  shift
  # Copied from factory_installer/factory_shim_service.sh.
  echo "${title}" >>${tty}
  setsid sh -c "exec script -afqc '$*' /dev/null <${tty} >>${tty} 2>&1 &"
}

enable_debug_console() {
  local tty="$1"
  echo -e "debug console enabled on ${tty}"
  invoke_terminal "${tty}" "[Bootstrap Debug Console]" "/bin/busybox sh"
}

#get a partition block device from a disk path and a part number
get_part_dev() {
  local disk="$1"
  local partition="$2"

  #disk paths ending with a number will have a "p" before the partition number
  last_char="$(echo -n "$disk" | tail -c 1)"
  if [ "$last_char" -eq "$last_char" ] 2>/dev/null; then
    echo "${disk}p${partition}"
  else
    echo "${disk}${partition}"
  fi
}

find_rootfs_partitions() {
  local disks=$(fdisk -l | sed -n "s/Disk \(\/dev\/.*\):.*/\1/p")
  if [ ! "${disks}" ]; then
    return 1
  fi

  for disk in $disks; do
    local partitions=$(fdisk -l $disk | sed -n "s/^[ ]\+\([0-9]\+\).*shimboot_rootfs:\(.*\)$/\1:\2/p")
    if [ ! "${partitions}" ]; then
      continue
    fi
    for partition in $partitions; do
      get_part_dev "$disk" "$partition"
    done
  done
}

find_chromeos_partitions() {
  local roota_partitions="$(cgpt find -l ROOT-A)"
  local rootb_partitions="$(cgpt find -l ROOT-B)"

  if [ "$roota_partitions" ]; then
    for partition in $roota_partitions; do
      echo "${partition}:ChromeOS_ROOT-A:CrOS"
    done
  fi
  
  if [ "$rootb_partitions" ]; then
    for partition in $rootb_partitions; do
      echo "${partition}:ChromeOS_ROOT-B:CrOS"
    done
  fi
}

find_all_partitions() {
  echo "$(find_chromeos_partitions)"
  echo "$(find_rootfs_partitions)"
}

#from original bootstrap.sh
move_mounts() {
  local base_mounts="/sys /proc /dev"
  local newroot_mnt="$1"
  for mnt in $base_mounts; do
    # $mnt is a full path (leading '/'), so no '/' joiner
    mkdir -p "$newroot_mnt$mnt"
    mount -n -o move "$mnt" "$newroot_mnt$mnt"
  done
}

print_license() {
  local shimboot_version="$(cat /opt/.shimboot_version)"
  if [ -f "/opt/.shimboot_version_dev" ]; then
    local git_hash="$(cat /opt/.shimboot_version_dev)"
    local suffix="-dev-$git_hash"
  fi
  cat << EOF 
Shimboot ${shimboot_version}${suffix}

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
EOF
}

#print $1 repeated $2 times
print_repeat() {
  local n="$2"
  local str=""
  while [ "$n" -gt 0 ]; do
    str="$str$1"
    n=$((n-1))
  done
  echo -n "$str"
}

#print $1 spaces
print_spaces() {
  print_repeat " " "$1"
}

#print the indent that centers a block $1 columns wide on the terminal
#the width is passed in instead of measured, because the colored strings
#contain escape codes that take up no space on the screen
get_center_pad() {
  local width="$1"
  local cols="$(stty size 2>/dev/null | cut -d' ' -f2)"
  [ "$cols" -gt 0 ] 2>/dev/null || cols=80
  local pad=$(( (cols - width) / 2 ))
  [ "$pad" -lt 0 ] && pad=0
  print_spaces "$pad"
}

#the art is 101 columns wide (figlet "DOS Rebel" font). each line has its own
#color, a cyan gradient from dark at the top to light at the bottom
print_banner() {
  local pad="$(get_center_pad 101)"

  echo
  echo -e "${pad}\033[38;5;39m  █████████  █████   █████ █████ ██████   ██████ ███████████     ███████       ███████    ███████████\033[0m"
  echo -e "${pad}\033[38;5;39m ███░░░░░███░░███   ░░███ ░░███ ░░██████ ██████ ░░███░░░░░███  ███░░░░░███   ███░░░░░███ ░█░░░███░░░█\033[0m"
  echo -e "${pad}\033[38;5;38m░███    ░░░  ░███    ░███  ░███  ░███░█████░███  ░███    ░███ ███     ░░███ ███     ░░███░   ░███  ░\033[0m"
  echo -e "${pad}\033[38;5;44m░░█████████  ░███████████  ░███  ░███░░███ ░███  ░██████████ ░███      ░███░███      ░███    ░███\033[0m"
  echo -e "${pad}\033[38;5;45m ░░░░░░░░███ ░███░░░░░███  ░███  ░███ ░░░  ░███  ░███░░░░░███░███      ░███░███      ░███    ░███\033[0m"
  echo -e "${pad}\033[38;5;45m ███    ░███ ░███    ░███  ░███  ░███      ░███  ░███    ░███░░███     ███ ░░███     ███     ░███\033[0m"
  echo -e "${pad}\033[38;5;51m░░█████████  █████   █████ █████ █████     █████ ███████████  ░░░███████░   ░░░███████░      █████\033[0m"
  echo -e "${pad}\033[38;5;51m ░░░░░░░░░  ░░░░░   ░░░░░ ░░░░░ ░░░░░     ░░░░░ ░░░░░░░░░░░     ░░░░░░░       ░░░░░░░       ░░░░░\033[0m"
  echo
  echo -e "$(get_center_pad 12)\033[38;5;245mby \033[38;5;213mMpod-soft\033[0m"
  echo
}

print_selector() {
  local rootfs_partitions="$1"
  local i=1
  #the box is 68 columns wide like the installer's, and every row keeps 5
  #columns of space inside the borders
  local pad="$(get_center_pad 68)"

  print_box_edge "$pad" "" "╭" "─" "╮" "Select an OS to boot"
  print_box_row "$pad" "" "│" "" 0

  if [ "${rootfs_partitions}" ]; then
    for rootfs_partition in $rootfs_partitions; do
      #i don't know of a better way to split a string in the busybox shell
      local part_path=$(echo $rootfs_partition | cut -d ":" -f 1)
      local part_name=$(echo $rootfs_partition | cut -d ":" -f 2)
      #a blank row between entries, then "[i]   name" on the left and the
      #device path right-aligned
      [ "$i" -gt 1 ] && print_box_row "$pad" "" "│" "" 0
      local label="[${i}]   ${part_name}"
      local fill=$(( 56 - ${#label} - ${#part_path} ))
      [ "$fill" -lt 1 ] && fill=1
      print_box_row "$pad" "" "│" \
        "  ${c_num}[${i}]${c_reset}   ${part_name}$(print_spaces "$fill")${c_dim}${part_path}${c_reset}  " \
        $(( 4 + ${#label} + fill + ${#part_path} ))
      i=$((i+1))
    done
  else
    for msg in "no bootable partitions found." "please see the shimboot documentation" "to mark a partition as bootable."; do
      print_box_row "$pad" "" "│" "  $msg" $(( 2 + ${#msg} ))
    done
  fi

  print_box_row "$pad" "" "│" "" 0
  print_box_edge "$pad" "" "├" "─" "┤"
  print_box_row "$pad" "" "│" "" 0
  print_box_row "$pad" "" "│" "  ${c_warn}[i]${c_reset}   install shimboot to internal disk" 41
  print_box_row "$pad" "" "│" "" 0
  print_box_edge "$pad" "" "╰" "─" "╯"
  echo
  echo "$(get_center_pad 42)${c_num}[q]${c_dim} reboot      ${c_num}[s]${c_dim} shell      ${c_num}[l]${c_dim} license${c_reset}"
  echo
  #leave the cursor where get_selection's prompt lines up with the entries
  echo -n "${pad}      "
}

get_selection() {
  local rootfs_partitions="$1"
  local i=1

  read -p "Your selection: " selection
  if [ "$selection" = "q" ]; then
    echo "rebooting now."
    reboot -f
  elif [ "$selection" = "s" ]; then
    reset
    enable_debug_console "$TTY1"
    return 0
  elif [ "$selection" = "l" ]; then
    clear
    print_license
    echo
    read -p "press [enter] to return to the bootloader menu"
    return 1
  elif [ "$selection" = "i" ]; then
    install_to_disk
    return 1
  fi

  local selection_cmd="$(echo "$selection" | cut -d' ' -f1)"
  if [ "$selection_cmd" = "rescue" ]; then
    selection="$(echo "$selection" | cut -d' ' -f2-)"
    rescue_mode="1"
  else
    rescue_mode=""
  fi

  for rootfs_partition in $rootfs_partitions; do
    local part_path=$(echo $rootfs_partition | cut -d ":" -f 1)
    local part_name=$(echo $rootfs_partition | cut -d ":" -f 2)
    local part_flags=$(echo $rootfs_partition | cut -d ":" -f 3)

    if [ "$selection" = "$i" ]; then
      echo "selected $part_path"
      if [ "$part_flags" = "CrOS" ]; then
        echo "booting chrome os partition"
        print_donor_selector "$rootfs_partitions"
        get_donor_selection "$rootfs_partitions" "$part_path"
      else
        boot_target "$part_path"
      fi
      return 1
    fi

    i=$((i+1))
  done
  
  echo "invalid selection"
  sleep 1
  return 1
}

copy_progress() {
  local source="$1"
  local destination="$2"
  mkdir -p "$destination"
  tar -cf - -C "${source}" . | pv -f | tar -xf - -C "${destination}"
}

print_donor_selector() {
  local rootfs_partitions="$1"
  local i=1;

  echo "Choose a partition to copy firmware and modules from:";

  for rootfs_partition in $rootfs_partitions; do
    local part_path=$(echo $rootfs_partition | cut -d ":" -f 1)
    local part_name=$(echo $rootfs_partition | cut -d ":" -f 2)
    local part_flags=$(echo $rootfs_partition | cut -d ":" -f 3)

    if [ "$part_flags" = "CrOS" ]; then
      continue;
    fi

    echo "${i}) ${part_name} on ${part_path}"
    i=$((i+1))
  done
}

yes_no_prompt() {
  local prompt="$1"
  local var_name="$2"

  while true; do
    read -p "$prompt" temp_result

    if [ "$temp_result" = "y" ] || [ "$temp_result" = "n" ]; then
      #the busybox shell has no other way to declare a variable from a string
      #the declare command and printf -v are both bashisms
      eval "$var_name='$temp_result'"
      return 0
    else
      echo "invalid selection"
    fi
  done
}

get_donor_selection() {
  local rootfs_partitions="$1"
  local target="$2"
  local i=1;
  read -p "Your selection: " selection

  for rootfs_partition in $rootfs_partitions; do
    local part_path=$(echo $rootfs_partition | cut -d ":" -f 1)
    local part_name=$(echo $rootfs_partition | cut -d ":" -f 2)
    local part_flags=$(echo $rootfs_partition | cut -d ":" -f 3)

    if [ "$part_flags" = "CrOS" ]; then
      continue;
    fi

    if [ "$selection" = "$i" ]; then
      echo "selected $part_path as the donor partition"
      yes_no_prompt "would you like to spoof verified mode? this is useful if you're planning on using chrome os while enrolled. (y/n): " use_crossystem
      yes_no_prompt "would you like to spoof an invalid hwid? this will forcibly prevent the device from being enrolled. (y/n): " invalid_hwid
      boot_chromeos "$target" "$part_path" "$use_crossystem" "$invalid_hwid"
    fi

    i=$((i+1))
  done

  echo "invalid selection"
  sleep 1
  return 1
}

exec_init() {
  if [ "$rescue_mode" = "1" ]; then
    echo "entering a rescue shell instead of starting init"
    echo "once you are done fixing whatever is broken, run 'exec /sbin/init' to continue booting the system normally"
    
    if [ -f "/bin/bash" ]; then
      exec /bin/bash < "$TTY1" >> "$TTY1" 2>&1
    else
      exec /bin/sh < "$TTY1" >> "$TTY1" 2>&1
    fi
  else
    exec /sbin/init < "$TTY1" >> "$TTY1" 2>&1
  fi
}

boot_target() {
  local target="$1"

  echo "moving mounts to newroot"
  mkdir /newroot
  #use cryptsetup to check if the rootfs is encrypted
  if [ -x "$(command -v cryptsetup)" ] && cryptsetup luksDump "$target" >/dev/null 2>&1; then
    cryptsetup open $target rootfs
    mount /dev/mapper/rootfs /newroot
  else
    mount $target /newroot
  fi
  #bind mount /dev/console to show systemd boot msgs
  if [ -f "/bin/frecon-lite" ]; then 
    rm -f /dev/console
    touch /dev/console #this has to be a regular file otherwise the system crashes afterwards
    mount -o bind "$TTY1" /dev/console
  fi
  move_mounts /newroot

  echo "switching root"
  mkdir -p /newroot/bootloader
  pivot_root /newroot /newroot/bootloader
  exec_init
}

boot_chromeos() {
  local target="$1"
  local donor="$2"
  local use_crossystem="$3"
  local invalid_hwid="$4"
  
  echo "mounting target"
  mkdir /newroot
  mount -o ro $target /newroot

  echo "mounting tmpfs"
  mount -t tmpfs -o mode=1777 none /newroot/tmp
  mount -t tmpfs -o mode=0555 run /newroot/run
  mkdir -p -m 0755 /newroot/run/lock

  echo "mounting donor partition"
  local donor_mount="/newroot/tmp/donor_mnt"
  local donor_files="/newroot/tmp/donor"
  mkdir -p $donor_mount
  mount -o ro $donor $donor_mount
  echo "copying modules and firmware to tmpfs (this may take a while)"
  copy_progress $donor_mount/lib/modules $donor_files/lib/modules
  copy_progress $donor_mount/lib/firmware $donor_files/lib/firmware
  mount -o bind $donor_files/lib/modules /newroot/lib/modules
  mount -o bind $donor_files/lib/firmware /newroot/lib/firmware
  umount $donor_mount
  rm -rf $donor_mount

  if [ -e "/newroot/etc/init/tpm-probe.conf" ]; then
    echo "applying chrome os flex patches"
    mkdir -p /newroot/tmp/empty
    mount -o bind /newroot/tmp/empty /sys/class/tpm

    cat /newroot/etc/lsb-release | sed "s/DEVICETYPE=OTHER/DEVICETYPE=CHROMEBOOK/" > /newroot/tmp/lsb-release
    mount -o bind /newroot/tmp/lsb-release /newroot/etc/lsb-release
  fi

  echo "patching chrome os rootfs"
  cat /newroot/etc/ui_use_flags.txt | sed "/reven_branding/d" | sed "/os_install_service/d" > /newroot/tmp/ui_use_flags.txt
  mount -o bind /newroot/tmp/ui_use_flags.txt /newroot/etc/ui_use_flags.txt

  cp /opt/mount-encrypted /newroot/tmp/mount-encrypted
  cp /newroot/usr/sbin/mount-encrypted /newroot/tmp/mount-encrypted.real
  mount -o bind /newroot/tmp/mount-encrypted /newroot/usr/sbin/mount-encrypted
  
  cat /newroot/etc/init/boot-splash.conf | sed '/^script$/a \  pkill frecon-lite || true' > /newroot/tmp/boot-splash.conf
  mount -o bind /newroot/tmp/boot-splash.conf /newroot/etc/init/boot-splash.conf
  
  if [ "$use_crossystem" = "y" ]; then
    echo "patching crossystem"
    cp /opt/crossystem /newroot/tmp/crossystem
    if [ "$invalid_hwid" = "y" ]; then
      sed -i 's/block_devmode/hwid/' /newroot/tmp/crossystem
    fi

    cp /newroot/usr/bin/crossystem /newroot/tmp/crossystem_old
    mount -o bind /newroot/tmp/crossystem /newroot/usr/bin/crossystem
  fi

  echo "moving mounts"
  move_mounts /newroot

  echo "switching root"
  mkdir -p /newroot/tmp/bootloader
  pivot_root /newroot /newroot/tmp/bootloader

  echo "starting init"
  /sbin/modprobe zram
  exec_init
}

#installer: copy the drive shimboot was booted from onto another disk, so
#the chromebook can run shimboot without the usb drive

#strip the partition number from a partition path (the reverse of
#get_part_dev): /dev/sda2 -> /dev/sda, /dev/mmcblk0p2 -> /dev/mmcblk0
get_part_disk() {
  case "$1" in
    *[0-9]p[0-9]*) echo "$1" | sed 's/p[0-9]*$//' ;;
    *) echo "$1" | sed 's/[0-9]*$//' ;;
  esac
}

#print the disk holding the partition mounted as /, which is the bootloader
#partition the kernel was started from
find_root_disk() {
  local root_dev=""
  for dev in $(sed -n 's/^[0-9]* [0-9]* \([0-9]*:[0-9]*\) [^ ]* \/ .*/\1/p' /proc/self/mountinfo 2>/dev/null); do
    root_dev="$dev"
  done
  [ "$root_dev" ] && [ -f "/sys/dev/block/$root_dev/partition" ] || return 0
  local disk="$(sed -n 's/^DEVNAME=//p' "/sys/dev/block/$root_dev/../uevent" 2>/dev/null)"
  [ "$disk" ] && echo "/dev/$disk"
}

#print "<disk> certain" or "<disk> guess" for the drive shimboot was booted
#from, or nothing if it can't be told. the firmware passes the guid of the
#kernel partition it booted as kern_guid, which pins the drive down when the
#disk mounted as / agrees. without that, the disk mounted as / or the only
#disk with a shimboot rootfs is a guess
find_source_disk() {
  local root_disk="$(find_root_disk)"
  local kern_guid="$(sed -n 's/.*kern_guid=\([0-9a-fA-F-]*\).*/\1/p' /proc/cmdline 2>/dev/null)"
  local kern_part=""
  if [ "$kern_guid" ]; then
    #-1 makes cgpt fail when the guid is on more than one disk
    kern_part="$(cgpt find -1 -u "$kern_guid" 2>/dev/null)" || kern_part=""
  fi
  case "$kern_part" in
    /dev/*[!/a-z0-9]*) ;;
    /dev/*[0-9])
      local kern_disk="$(get_part_disk "$kern_part")"
      if [ "${root_disk:-$kern_disk}" = "$kern_disk" ]; then
        echo "$kern_disk certain"
      fi
      return 0
      ;;
  esac
  if [ "$root_disk" ]; then
    echo "$root_disk guess"
    return 0
  fi

  local disks=""
  for rootfs_part in $(find_rootfs_partitions 2>/dev/null | cut -d ":" -f 1); do
    local disk="$(get_part_disk "$rootfs_part")"
    case " $disks " in
      *" $disk "*) ;;
      *) disks="$disks $disk" ;;
    esac
  done
  set -- $disks
  if [ "$#" = 1 ]; then
    echo "$1 guess"
  fi
}

#names of the whole disks fdisk can see (sda, mmcblk0, nvme0n1...), without
#mmc boot areas, loop devices and the like
list_disks() {
  for disk in $(fdisk -l 2>/dev/null | sed -n 's/^Disk \/dev\/\([^:]*\):.*/\1/p'); do
    case "$disk" in
      sd[a-z]|sd[a-z][a-z]|mmcblk[0-9]|mmcblk[0-9][0-9]|nvme[0-9]n[0-9]|nvme[0-9][0-9]n[0-9])
        echo "$disk"
        ;;
    esac
  done
}

#size of disk $1 (like mmcblk0) in 512 byte sectors, 0 if unknown
get_disk_sectors() {
  local sectors="$(cat "/sys/block/$1/size" 2>/dev/null)"
  [ "$sectors" -gt 0 ] 2>/dev/null || sectors=0
  echo "$sectors"
}

#a size in 512 byte sectors as decimal gigabytes, like "31.2 GB"
format_size() {
  local tenths=$(( $1 / 195312 ))
  echo "$(( tenths / 10 )).$(( tenths % 10 )) GB"
}

#model of disk $1 from sysfs, as printable ascii of at most 16 characters
get_disk_model() {
  local model="$(cat "/sys/block/$1/device/model" 2>/dev/null)"
  [ "$model" ] || model="$(cat "/sys/block/$1/device/name" 2>/dev/null)"
  model="$(echo "$model" | sed 's/[^ -~]//g; s/^ *//' | cut -c 1-16 | sed 's/ *$//')"
  echo "${model:-unknown model}"
}

#kind of disk $1, to tell internal storage apart from usb drives and sd cards
get_disk_kind() {
  case "$1" in
    nvme*) echo "NVMe" ;;
    mmcblk*)
      case "$(cat "/sys/block/$1/device/type" 2>/dev/null)" in
        MMC) echo "eMMC" ;;
        SD) echo "SD card" ;;
        *) echo "MMC" ;;
      esac
      ;;
    *)
      case "$(cd -P "/sys/block/$1" 2>/dev/null && pwd)" in
        */usb*) echo "USB" ;;
        */ata*) echo "SATA" ;;
        *) echo "disk" ;;
      esac
      ;;
  esac
}

#how many 512 byte sectors at the start of disk $1 (like sda) hold the
#shimboot image: up to the end of the last partition, plus the backup gpt
#right after it
get_image_sectors() {
  local image_end=0
  for part in /sys/block/$1/$1*; do
    local start="$(cat "$part/start" 2>/dev/null)"
    local size="$(cat "$part/size" 2>/dev/null)"
    #this runs as pid 1, where bad arithmetic would end the script
    [ "$start" -ge 0 ] 2>/dev/null && [ "$size" -gt 0 ] 2>/dev/null || continue
    [ $(( start + size )) -gt "$image_end" ] && image_end=$(( start + size ))
  done
  [ "$image_end" -gt 0 ] || return 1
  local sector_size="$(cat "/sys/block/$1/queue/logical_block_size" 2>/dev/null)"
  [ "$sector_size" -gt 0 ] 2>/dev/null || sector_size=512
  echo $(( image_end + 33 * sector_size / 512 ))
}

#installer boxes are 68 columns wide: 66 inside the borders, 60 of text
#  print_box_edge <indent> <color> <left corner> <line> <right corner> [title]
print_box_edge() {
  if [ "$6" ]; then
    local left=$(( (64 - ${#6}) / 2 ))
    echo "$1$2$3$(print_repeat "$4" "$left")${c_reset} ${c_title}$6${c_reset} $2$(print_repeat "$4" $(( 64 - ${#6} - left )))$5${c_reset}"
  else
    echo "$1$2$3$(print_repeat "$4" 66)$5${c_reset}"
  fi
}

#the text may contain color codes, so its visible width is passed in
#  print_box_row <indent> <color> <side> <text> <visible width of text>
print_box_row() {
  echo "$1$2$3${c_reset}   $4$(print_spaces $(( 60 - $5 )))   $2$3${c_reset}"
}

#one disk in the installer's list. [note] replaces the kind column
#  print_disk_row <indent> <label> <label color> <row color> <disk> [note]
print_disk_row() {
  local size="$(format_size "$(get_disk_sectors "$5")")"
  local model="$(get_disk_model "$5")"
  local kind="${6:-$(get_disk_kind "$5")}"
  local c_kind="$c_dim"
  [ "$6" ] && c_kind="$c_warn"
  local row="$3$2${c_reset}$4$(print_spaces $(( 6 - ${#2} )))/dev/$5"
  row="$row$(print_spaces $(( 18 - ${#5} - ${#size} )))$size   $model"
  row="$row$(print_spaces $(( 28 - ${#model} - ${#kind} )))${c_kind}$kind${c_reset}"
  print_box_row "$1" "" "│" "$row" 60
}

#a box of ascii text lines, then wait for enter
#  show_notice <color> <title> <line>...
show_notice() {
  local pad="$(get_center_pad 68)"
  local color="$1"
  local title="$2"
  shift 2
  echo
  print_box_edge "$pad" "$color" "╭" "─" "╮" "$title"
  print_box_row "$pad" "$color" "│" "" 0
  for line in "$@"; do
    print_box_row "$pad" "$color" "│" "$line" "${#line}"
  done
  print_box_row "$pad" "$color" "│" "" 0
  print_box_edge "$pad" "$color" "╰" "─" "╯"
  echo
  echo -n "$pad"
  read -p "press [enter] to return to the bootloader menu"
}

install_to_disk() {
  local pad="$(get_center_pad 68)"
  clear
  print_banner

  local found="$(find_source_disk)"
  if [ ! "$found" ]; then
    show_notice "$c_red" "Cannot install" \
      "could not tell which drive shimboot was booted from," \
      "so nothing will be installed."
    return 1
  fi
  local source="${found% *}"
  local how="${found#* }"
  local source_name="${source#/dev/}"
  local source_sectors="$(get_disk_sectors "$source_name")"
  local image_sectors="$(get_image_sectors "$source_name")"
  if [ ! "$image_sectors" ] || [ "$source_sectors" = 0 ]; then
    show_notice "$c_red" "Cannot install" "could not read the size or partitions of $source."
    return 1
  fi
  #dd copies whole 4M blocks (8192 sectors), so the target must fit those
  local blocks=$(( (image_sectors + 8191) / 8192 ))
  local copy_sectors=$(( blocks * 8192 ))
  [ "$copy_sectors" -gt "$source_sectors" ] && copy_sectors="$source_sectors"

  local others=""
  local targets=""
  local count=0
  for name in $(list_disks); do
    [ "$name" = "$source_name" ] && continue
    local sectors="$(get_disk_sectors "$name")"
    [ "$sectors" -gt 0 ] || continue
    others="$others $name"
    if [ "$sectors" -ge "$copy_sectors" ]; then
      targets="$targets $name"
      count=$((count+1))
    fi
  done
  if [ ! "$others" ]; then
    show_notice "$c_red" "Cannot install" "no disk other than the boot drive $source was found."
    return 1
  fi

  print_box_edge "$pad" "" "╭" "─" "╮" "Install shimboot to disk"
  print_box_row "$pad" "" "│" "" 0
  if [ "$how" = "certain" ]; then
    print_disk_row "$pad" "from" "$c_dim" "$c_dim" "$source_name"
  else
    print_disk_row "$pad" "from" "$c_dim" "$c_dim" "$source_name" "unverified"
  fi
  print_box_row "$pad" "" "│" "" 0
  local i=1
  for name in $others; do
    case " $targets " in
      *" $name "*)
        print_disk_row "$pad" "[$i]" "$c_num" "" "$name"
        i=$((i+1))
        ;;
      *)
        print_disk_row "$pad" "--" "$c_dim" "$c_dim" "$name" "too small"
        ;;
    esac
  done
  print_box_row "$pad" "" "│" "" 0
  print_box_edge "$pad" "" "╰" "─" "╯"
  if [ "$how" != "certain" ]; then
    local note="$source is only a guess: check that it is your boot drive"
    echo "$(get_center_pad ${#note})${c_warn}$note${c_reset}"
  fi
  if [ "$count" = 0 ]; then
    show_notice "$c_red" "Cannot install" "no disk is big enough for the $(format_size "$copy_sectors") shimboot image."
    return 1
  fi

  local keys="[1-$count]"
  [ "$count" = 1 ] && keys="[1]"
  local hint="$keys choose the disk   [enter] cancel"
  echo "$(get_center_pad ${#hint})${c_num}$keys${c_dim} choose the disk   ${c_num}[enter]${c_dim} cancel${c_reset}"
  echo
  echo -n "$pad"
  local choice
  read -p "Install to: " choice
  local target_name=""
  i=1
  for name in $targets; do
    [ "$choice" = "$i" ] && target_name="$name"
    i=$((i+1))
  done
  if [ ! "$target_name" ]; then
    if [ "$choice" ]; then
      echo "invalid selection"
      sleep 1
    fi
    return 1
  fi

  #never write to the drive we booted from, or to a disk that is in use
  local target="/dev/$target_name"
  if [ "$target" = "$source" ]; then
    show_notice "$c_red" "Cannot install" "$target is the drive shimboot was booted from."
    return 1
  fi
  if cat /proc/mounts | grep -qE "^$target(p?[0-9]+)? "; then
    show_notice "$c_red" "Cannot install" "$target has mounted partitions, refusing to erase it."
    return 1
  fi

  local size="$(format_size "$(get_disk_sectors "$target_name")")"
  local model="$(get_disk_model "$target_name")"
  local art_pad="$(get_center_pad 58)"
  clear
  echo
  echo "$art_pad${c_red}██╗    ██╗ █████╗ ██████╗ ███╗   ██╗██╗███╗   ██╗ ██████╗${c_reset}"
  echo "$art_pad${c_red}██║    ██║██╔══██╗██╔══██╗████╗  ██║██║████╗  ██║██╔════╝${c_reset}"
  echo "$art_pad${c_red}██║ █╗ ██║███████║██████╔╝██╔██╗ ██║██║██╔██╗ ██║██║  ███╗${c_reset}"
  echo "$art_pad${c_red}██║███╗██║██╔══██║██╔══██╗██║╚██╗██║██║██║╚██╗██║██║   ██║${c_reset}"
  echo "$art_pad${c_red}╚███╔███╔╝██║  ██║██║  ██║██║ ╚████║██║██║ ╚████║╚██████╔╝${c_reset}"
  echo "$art_pad${c_red} ╚══╝╚══╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝╚═╝╚═╝  ╚═══╝ ╚═════╝${c_reset}"
  echo
  print_box_edge "$pad" "$c_red" "╔" "═" "╗"
  print_box_row "$pad" "$c_red" "║" "" 0
  #the size and model move to the second line when the first would not fit
  local warn_disk="${c_title}WARNING:${c_reset} everything on ${c_warn}$target${c_reset}"
  local warn_info="(${c_warn}$size${c_reset}, ${c_warn}$model${c_reset})"
  local warn_end="will be ${c_red}ERASED.${c_reset}"
  local disk_width=$(( 23 + ${#target} ))
  local info_width=$(( 4 + ${#size} + ${#model} ))
  if [ $(( disk_width + 1 + info_width )) -le 60 ]; then
    print_box_row "$pad" "$c_red" "║" "$warn_disk $warn_info" $(( disk_width + 1 + info_width ))
    print_box_row "$pad" "$c_red" "║" "$warn_end" 15
  else
    print_box_row "$pad" "$c_red" "║" "$warn_disk" "$disk_width"
    print_box_row "$pad" "$c_red" "║" "$warn_info $warn_end" $(( info_width + 16 ))
  fi
  print_box_row "$pad" "$c_red" "║" "" 0
  local copy_note="it will be replaced by a copy of $source ($(format_size "$copy_sectors"))"
  print_box_row "$pad" "$c_red" "║" "${c_dim}$copy_note${c_reset}" ${#copy_note}
  if [ "$how" != "certain" ]; then
    local guess_note="$source was only guessed to be the boot drive"
    print_box_row "$pad" "$c_red" "║" "${c_warn}$guess_note${c_reset}" ${#guess_note}
  fi
  print_box_row "$pad" "$c_red" "║" "" 0
  print_box_edge "$pad" "$c_red" "╚" "═" "╝"
  echo
  local ask="type $target_name to erase it, anything else cancels"
  echo "$(get_center_pad ${#ask})type ${c_warn}$target_name${c_reset} to erase it, anything else cancels"
  echo
  echo -n "$pad"
  local answer
  IFS= read -r -p "> " answer
  if [ "$answer" != "$target_name" ]; then
    echo
    echo "${pad}${c_green}cancelled, nothing was written.${c_reset}"
    sleep 2
    return 1
  fi

  clear
  echo
  echo "${pad}${c_title}installing shimboot to $target${c_reset}"
  echo "${pad}${c_dim}copying $(format_size "$copy_sectors") from $source${c_reset}"
  echo "${pad}${c_warn}do not unplug anything or power off until it is done${c_reset}"
  echo
  #pv shows the progress. both dd exit codes are checked: the reader's comes
  #back through fd 3, the writer's is the exit code of the whole pipeline
  local read_status
  local write_status
  read_status="$( { { dd if="$source" bs=4M count="$blocks" 2>/dev/null; echo "$?" >&3; } \
    | pv -f -s "$(( blocks * 4 ))m" | dd of="$target" bs=4M conv=fsync 2>/dev/null; } 3>&1 )"
  write_status="$?"
  if [ "$read_status" != 0 ] || [ "$write_status" != 0 ]; then
    local reason="reading $source failed (dd exit code ${read_status:-?})."
    [ "$write_status" != 0 ] && reason="writing $target failed (dd exit code $write_status)."
    show_notice "$c_red" "Install failed" "$reason" \
      "$target is probably not bootable now." \
      "nothing was written to $source."
    return 1
  fi

  echo
  #recovery mode only boots usb drives and sd cards, so the copy on the
  #internal disk boots by itself only in developer mode
  local done_line="Done. shimboot is installed on $target."
  local boot_line="on $target. Unplug the USB once it has booted."
  print_box_edge "$pad" "$c_green" "╭" "─" "╮" "Installed"
  print_box_row "$pad" "$c_green" "│" "" 0
  print_box_row "$pad" "$c_green" "│" "${c_green}✓${c_reset} $done_line" $(( 2 + ${#done_line} ))
  print_box_row "$pad" "$c_green" "│" "" 0
  print_box_row "$pad" "$c_green" "│" "${c_title}With developer mode:${c_reset}" 20
  print_box_row "$pad" "$c_green" "│" "  press ${c_num}[enter]${c_reset}, unplug the USB and press ${c_num}Ctrl+D${c_reset} at boot." 57
  print_box_row "$pad" "$c_green" "│" "" 0
  print_box_row "$pad" "$c_green" "│" "${c_title}Without developer mode:${c_reset}" 23
  print_box_row "$pad" "$c_green" "│" "  boot from the USB in recovery mode and choose the system" 58
  print_box_row "$pad" "$c_green" "│" "  $boot_line" $(( 2 + ${#boot_line} ))
  print_box_row "$pad" "$c_green" "│" "" 0
  print_box_row "$pad" "$c_green" "│" "After logging in, run: ${c_num}sudo expand_rootfs${c_reset}" 41
  print_box_row "$pad" "$c_green" "│" "" 0
  print_box_edge "$pad" "$c_green" "╰" "─" "╯"
  echo
  echo -n "$pad"
  read -p "press [enter] to reboot"
  reboot -f
}

main() {
  echo "starting the shimboot bootloader"

  enable_debug_console "$TTY2"

  local valid_partitions="$(find_all_partitions)"

  while true; do
    clear
    print_banner
    print_selector "${valid_partitions}"

    if get_selection "${valid_partitions}"; then
      break
    fi
  done
}

trap - EXIT
main "$@"
sleep 1d

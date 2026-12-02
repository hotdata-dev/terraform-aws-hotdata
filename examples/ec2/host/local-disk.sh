#!/bin/bash
# Mounts the instance-store NVMe at /mnt/nvme: one device formatted as is,
# several striped (RAID-0). Runs on every boot, before k3s (the systemd unit
# hotdata-local-disk.service). k3s keeps its data, the kubelet's (pod
# ephemeral storage, where the read cache lands) and local-path volumes there.
#
# Fails when there is no instance store, so k3s does not start on the root
# disk instead. A stop/start (not a reboot) hands the instance blank devices:
# they are formatted again, and the cluster starts over empty.
set -euo pipefail
mnt=/mnt/nvme
mountpoint -q "$mnt" && exit 0

mapfile -t devs < <(lsblk -dpno NAME,MODEL | awk '/Instance Storage/ {print $1}')
if [ "${#devs[@]}" -eq 0 ]; then
  echo "no instance-store NVMe on this instance type" >&2
  exit 1
fi

if [ "${#devs[@]}" -gt 1 ]; then
  dev=/dev/md/hotdata
  [ -e "$dev" ] || mdadm --assemble --scan || true
  [ -e "$dev" ] || mdadm --create "$dev" --name=hotdata --homehost=any \
    --level=0 --raid-devices="${#devs[@]}" "${devs[@]}" --run
else
  dev=${devs[0]}
fi

blkid -s TYPE -o value "$dev" >/dev/null || mkfs.xfs -f "$dev"
mkdir -p "$mnt"
mount -o noatime "$dev" "$mnt"
mkdir -p "$mnt/k3s" "$mnt/kubelet" "$mnt/k3s-storage"

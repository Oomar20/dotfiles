#!/bin/bash
# Repoint Steam Proton bind mounts (compatdata/shadercache) to /mnt/linuxstorage/games/steam/linux-data
set -e
cp -a /etc/fstab /etc/fstab.bak-steam-move
for m in "/mnt/storage/Games/Steam Games/steamapps/compatdata" "/mnt/storage/Games/Steam Games/steamapps/shadercache" \
         /mnt/storage/Games/SteamLibrary/steamapps/compatdata /mnt/storage/Games/SteamLibrary/steamapps/shadercache \
         /mnt/storage/SteamLibrary/steamapps/compatdata /mnt/storage/SteamLibrary/steamapps/shadercache; do
  umount "$m" 2>/dev/null || true
done
sed -i -e 's#^/home/Omar/.local/share/Steam/linux-data/#/mnt/linuxstorage/games/steam/linux-data/#' \
       -e '/^\/mnt\/linuxstorage\/games\/steam\/linux-data\//s#x-systemd.requires=/mnt/storage #x-systemd.requires=/mnt/storage,x-systemd.requires=/mnt/linuxstorage #' /etc/fstab
systemctl daemon-reload
mount -a
grep -n linux-data /etc/fstab
findmnt -o TARGET,SOURCE | grep linux-data

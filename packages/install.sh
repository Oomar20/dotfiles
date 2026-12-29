#!/usr/bin/env bash
# Installs the packages these configs need on a fresh Fedora. Asks for sudo.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
fedora="$(rpm -E %fedora)"

sudo dnf install -y \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$fedora.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$fedora.noarch.rpm"
sudo dnf copr enable -y lionheartp/Hyprland

grep -vE '^(#|$)' "$here/dnf.txt" | xargs sudo dnf install -y --allowerasing

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
grep -vE '^(#|$)' "$here/flatpak.txt" | xargs flatpak install --user -y flathub

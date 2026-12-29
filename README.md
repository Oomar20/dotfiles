# dotfiles

The configs and scripts from my Fedora 44 laptop (HP Pavilion Gaming, NVIDIA). I use Hyprland, usually with Island, a desktop shell I made with Quickshell.

## What's here

| Folder | Contents |
|---|---|
| `island/` | Island: bar, pill, launcher, notifications, lock screen, widgets and its helper daemon. It has [its own README](island/README.md). |
| `hyprland/` | The older Hyprland session: Hyprland, Waybar, Mako, Hyprpaper and the YouTube Music controls in Waybar |
| `scripts/` | Small helper scripts and the services that run them |
| `obsidian/` | Vault settings, CSS, the Home page, the morning journal job and the time tracker |
| `terminal/` | fish, bash, kitty, Ghostty, fastfetch and git |
| `desktop/` | GTK and KDE look, shortcuts, default apps and launchers |
| `apps/` | Zed, rustyfiles, MangoHud, Vesktop and Claude Code |
| `wallpapers/` | Four pictures, plus links to the ones from Wallhaven |
| `packages/` | dnf and Flatpak lists with an install script |
| `system/` | Files from `/etc` that are put back by hand |

### The scripts

| Script | What it does |
|---|---|
| `hypr-launch`, `hypr-launch-ws-daemon` | Open an app on the workspace it was started from, even if you switch away while it loads |
| `mute-focused` | Mute only the window in front |
| `volume-osd` | Change the volume and show it as a notification |
| `tv` | Mirror or extend to a TV over HDMI, send it the sound, or cast over Wi-Fi |
| `heavy` | Run a command with a memory limit (8 GB) |
| `game-launchers` | Make launchers and icons for installed Steam and Heroic games |
| `appimage-icons` | Give AppImage launchers their real icon |
| `minecraft-discord-bridge`, `osu-discord-bridge` | Show Minecraft and osu! correctly in Discord |
| `rofi-wifi-menu` | Wi-Fi menu for rofi. Not used at the moment |

## Save changes

`dotfiles-sync.timer` copies the live configs here every evening at 21:00, then commits and pushes what changed. It holds back a file if the changes look private, such as a key, a password, an email or server address, or a word listed in `~/.config/dotfiles/private-words.txt`, and shows a notification.

To do the same right away:

```bash
./dotfiles.sh sync
```

If a held file is fine to publish, run `./dotfiles.sh save` and commit it yourself. To track another file, add a line to `files.txt`.

## Set up a new laptop

Install Fedora, clone this repo to `~/Code/dotfiles`, and run these from inside it.

1. Install the packages. This includes the NVIDIA driver, so remove `akmod-nvidia` and `xorg-x11-drv-nvidia-cuda` from `packages/dnf.txt` on a machine without an NVIDIA card.

   ```bash
   ./packages/install.sh
   ```

2. Copy the configs into place. Files that get replaced are kept in `~/.local/state/dotfiles-backup/`. Paths are adjusted if your username is different. To restore one folder, add its name, as in `./dotfiles.sh restore terminal`.

   ```bash
   ./dotfiles.sh restore
   ```

3. Link Island and add it to the login screen.

   ```bash
   ~/Code/island/install.sh
   sudo install -m 644 ~/Code/island/session/island.desktop /usr/share/wayland-sessions/island.desktop
   ```

4. Turn on the services.

   ```bash
   systemctl --user daemon-reload
   systemctl --user enable --now appimage-icons.path game-launchers.path minecraft-discord-bridge.service syncthing.service
   ```

5. Load the GTK settings and switch to fish.

   ```bash
   dconf load / < desktop/dconf.ini
   chsh -s /usr/bin/fish
   ```

6. Download the Wallhaven pictures. Island uses the first one.

   ```bash
   wget -P ~/Pictures/wallpapers -i wallpapers/wallhaven.txt
   ```

7. Once the configs look right, turn on the evening save. Doing this earlier would replace the files in this repo with a new system's defaults.

   ```bash
   systemctl --user enable --now dotfiles-sync.timer
   ```

### By hand

- [Starship](https://starship.rs) draws the fish prompt. `config.fish` gives an error until it is installed.
- `.bashrc` and `.profile` load Rust and Deno. Install both with their own installers, or remove those lines.
- kitty and Mako ask for JetBrainsMono Nerd Font. Without it they use a fallback font.
- Install [rustyfiles](https://github.com/gelenmedya/rustyfiles) to `~/.local/bin`. Super+E opens it.
- These apps come from their own sites: Zed, Discord, Vesktop, Legcord, Chrome, ChatGPT, Claude Desktop, OpenChamber, OpenCode, [ytm-rs](https://github.com/grapedjuice/ytm-rs), Skiff, ZCode, dopeIPTV, Logseq and Prism Launcher.
- Copy `system/99-inotify.conf` to `/etc/sysctl.d/` and `system/60-weylus.rules` to `/etc/udev/rules.d/`.
- `system/fstab` is for reference only. Its disk IDs belong to the old laptop, and copying it over a new one can stop the system from booting. The game launcher service expects the same `/mnt` folders.
- Set your playlist link in `~/.config/ytmusic/ytmusic.conf.sh` and your location in `~/.local/state/island/settings.json`.

### Obsidian

The vault syncs with Syncthing. Let it finish syncing to `~/Obsidian/Notes` before you restore the `obsidian` group, then:

1. Install the Things theme and the Iconize and Dashy plugins. The settings expect all three.
2. Put `prompt.md` back in `~/.local/share/claude-journal/`, sign in to Claude Code, and run `systemctl --user enable --now claude-journal.timer`.
3. Put `rules.toml` back in `~/.local/share/time-tracker/`, install [awatcher](https://github.com/2e3s/awatcher) with its bundled ActivityWatch server to `~/.local/bin`, and enable `awatcher.service` and `timelog.timer`.

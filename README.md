# .dotfiles

Personal setup for **Pop!\_OS 24.04 LTS** running the **COSMIC** desktop, and
for **Windows 11**, with the same tools inside WSL (see [Windows 11](#windows-11)).

## Installation

```bash
cd ~
git clone https://github.com/muhammadk1607/dotfiles.git
cd dotfiles
./install.sh
```

Every step is idempotent, so re-run `./install.sh` any time to pick up changes.

```bash
./install.sh --list             # show the available steps
./install.sh mise vscode        # run only these steps
./install.sh --skip docker      # run everything except this one
```

## What it does

| Step          | What it sets up                                                                |
| ------------- | ------------------------------------------------------------------------------ |
| `dotfiles`    | Symlinks `dot/` into `~`, backing up anything already there                    |
| `apt`         | Packages from `lists/apt-packages.txt`, plus pipx tools                        |
| `ssh-restore` | Restores `~/.ssh` from your Bitwarden vault (see [SSH keys](#ssh-keys))        |
| `gh`          | GitHub CLI from GitHub's own apt repo                                          |
| `ssh`         | Generates `~/.ssh/id-github` and registers it with GitHub for auth and signing |
| `mise`        | node, ruby, python, java, gradle, go, pnpm and the Supabase CLI, plus npm globals, gems |
| `docker`      | Docker CE with the buildx and compose plugins                                  |
| `portainer`   | Portainer, a web UI for Docker, at https://localhost:9443                      |
| `vscode`      | VS Code and every extension in `lists/vscode-extensions.txt`                   |
| `claude`      | Claude Code CLI, Claude Desktop, and the mattpocock-skills, modern-web-guidance and muhammad-skills plugins (both accounts) |
| `whatsapp`    | WhatsApp MCP server for both Claude Code accounts (see [WhatsApp MCP](#whatsapp-mcp)) |
| `antigravity` | Antigravity IDE, with mattpocock's skills mirrored in as Antigravity skills    |
| `flatpak`     | COSMIC applets and GUI apps, from Flathub and Pop's `cosmic` remote            |
| `apps`        | Slack, Zoom, AnyDesk, RustDesk, rclone, Spotifast, ZapFast, fastfetch, onefetch, Bun and Deno |
| `gdrive`      | Signs rclone in to Google Drive and mounts it at `~/GoogleDrive` (see [Google Drive](#google-drive)) |
| `android`     | Android SDK, emulator and NDK, Watchman, scrcpy, and KVM access for the emulator |
| `fonts`       | Iosevka Slab and Term Slab                                                     |
| `completions` | Bash completions into `~/.config/bash-completion/completions`                  |
| `assets`      | Wallpapers into `~/Pictures/wallpapers`                                        |
| `cosmic`      | Restores COSMIC settings from `config/cosmic/`                                 |
| `system`      | ufw rules, inotify limits, `dialout` group for serial ports, default terminal  |

## Layout

```
install.sh      Orchestrator — runs the steps above
install.ps1     Windows orchestrator (see Windows 11 below)
bootstrap.ps1   One-line start for a fresh Windows machine
lib/            Shared shell helpers (logging, apt, releases)
scripts/        One script per step, each runnable on its own
windows/        The Windows helpers, step scripts and PowerShell profile
lists/          Everything that gets installed, one item per line
dot/            Files symlinked into ~
config/         COSMIC settings, the ssh config template, systemd units,
                and WSL and Windows Terminal settings (config/windows/)
completions/    Hand-written bash completions
templates/      Starting points for new scripts and machine-local config
wallpapers/     Wallpapers
```

## Keeping it current

Snapshot live state back into the repo, then commit the diff:

```bash
./scripts/export-vscode-extensions.sh   # → lists/vscode-extensions.txt
./scripts/export-cosmic-config.sh       # → config/cosmic/
```

After adding a key or editing `~/.ssh/config`, run `ssh-backup` (see
[SSH keys](#ssh-keys)).

`update` (a function in `.bashrc`) upgrades everything in place: apt, flatpak,
mise runtimes and CLIs, global npm and pnpm packages, deno, bun, pipx and gh
extensions. It also updates what apt can't see: the GitHub release `.deb`s
(RustDesk, fastfetch, onefetch, rclone), Spotifast, ZapFast, Zoom, Iosevka, the Antigravity skills,
the Android SDK, Watchman, scrcpy and Portainer.

The scripts behind those take `--update`, which only refreshes what is already
installed. Without it (as `./install.sh` runs them) they install what's missing
and update the rest.

## SSH keys

`~/.ssh` is backed up to Bitwarden, never to this (public) repo.

- **Back up:** `ssh-backup` (or `scripts/backup-ssh.sh`). Each file becomes a
  Secure Note in a vault folder named `SSH`; files over 6 000 characters
  (`known_hosts`) are split into `name [1/n]` chunks. Only changed files are
  written, and anything deleted locally is offered to the Bitwarden trash.
- **Restore:** happens early in `./install.sh`, or on its own with
  `./install.sh ssh-restore`. It asks for your Bitwarden login (master password
  + 2FA), writes the files with `0600`/`0644` permissions and locks the vault
  again. Existing files are never overwritten unless you pass `--force` to
  `scripts/restore-ssh.sh`, which keeps the local copy as `*.backup.<date>`.
- Secrets move only through pipes, never argv or temp files. Vault item names
  are validated, so nothing can be written outside `~/.ssh`.
- Skipped: dotfiles, `known_hosts.old`, `allowed_signers` (the `ssh` step
  regenerates it) and subdirectories.
- EU or self-hosted vault: `BW_SERVER=https://vault.bitwarden.eu ./install.sh`.
  Different folder name: `BW_SSH_FOLDER=...`.

## Google Drive

`./install.sh gdrive` mounts Google Drive at `~/GoogleDrive` through rclone and
a systemd user service (`rclone-gdrive`), so it remounts on every login.

rclone's shared Google OAuth client is being retired during 2026, so sign-in
uses your own client, stored in Bitwarden: an item named
`rclone-google-drive-client` with custom fields `client_id` and
`client_secret` ([how to make one](https://rclone.org/drive/#making-your-own-client-id)).
Without that item it falls back to the shared client. The secret goes straight
into rclone's config, never onto a command line.

- `GDRIVE_SCOPE=drive` for full Drive access. The default, `drive.file`, only
  sees files rclone created.
- `GDRIVE_CLIENT_ITEM=...` to read the client from a different item.

## WhatsApp MCP

`./install.sh whatsapp` sets up [whatsapp-mcp](https://github.com/lharries/whatsapp-mcp)
in `~/workspace/whatsapp-mcp` (override with `WHATSAPP_MCP_DIR`). It clones or
pulls the repo, applies `config/whatsapp-mcp/bridge.patch`, builds the Go
bridge and registers the `whatsapp` MCP server at user scope for both `claude`
and `claude-work`. It needs go (from the `mise` step), uv and git, and says
which are missing.

The patch moves the bridge to a current whatsmeow, since WhatsApp refuses the
version upstream pins, and binds its REST API to `127.0.0.1` rather than every
interface. Re-running the step takes the patch off, pulls, and puts it back.

The bridge runs as the `whatsapp-bridge` systemd user service. It only starts
once it is linked to your phone, so the first time:

```bash
cd ~/workspace/whatsapp-mcp/whatsapp-bridge
./whatsapp-bridge                      # scan the QR code: WhatsApp → Linked devices
# wait until it says it's connected, then Ctrl-C
systemctl --user start whatsapp-bridge
```

The session expires about every 20 days. When it does, the MCP tools stop
seeing new messages, and `journalctl --user -u whatsapp-bridge` shows it was
logged out. Scan again the same way, stopping the service first:

```bash
systemctl --user stop whatsapp-bridge
cd ~/workspace/whatsapp-mcp/whatsapp-bridge && ./whatsapp-bridge
systemctl --user start whatsapp-bridge
```

`whatsapp-bridge/store/` holds the session and your message history as SQLite
files. It stays outside this repo, and `.gitignore` blocks `*.db` and
`whatsapp-bridge/store/` in case a copy ever lands here. The server is
registered with `claude mcp add`; `~/.claude.json` is never copied in.

## Windows 11

On a fresh machine, open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/muhammadk1607/dotfiles/main/bootstrap.ps1 | iex
```

`bootstrap.ps1` lets your user run local scripts, installs Git and PowerShell 7
with winget, clones this repo to `~\dotfiles`, and starts `install.ps1`. That
asks for admin rights once, then works like `install.sh`:

```powershell
./install.ps1 -List             # show the available steps
./install.ps1 vscode fonts      # run only these steps
./install.ps1 -Skip android     # run everything except this one
```

Windows itself gets the desktop: apps, fonts, wallpapers and settings.
Development happens in **Ubuntu 24.04 inside WSL**, which the `wsl` step sets
up by running `./install.sh` there. `install.sh` notices it is in WSL and skips
the desktop steps (`--list` marks them).

| Step          | What it sets up                                                                |
| ------------- | ------------------------------------------------------------------------------ |
| `dotfiles`    | Developer Mode; links `.gitconfig`, `.gitignore`, `.gitmessage` and the PowerShell profile (`windows/profile.ps1`) |
| `wsl`         | WSL, Ubuntu 24.04 with systemd, mirrored networking, then `./install.sh` inside it |
| `ssh`         | Copies `~/.ssh` from WSL, where it is restored from Bitwarden                  |
| `apps`        | Everything in `lists/winget-packages.txt`, plus RustDesk, Spotifast and ZapFast from GitHub |
| `vscode`      | VS Code and every extension in `lists/vscode-extensions.txt`                   |
| `claude`      | Claude Desktop. Claude Code, its plugins, both accounts and WhatsApp MCP are in WSL |
| `antigravity` | The Antigravity IDE. The `agy` CLI and its skills are in WSL                   |
| `android`     | Android SDK, emulator and NDK, scrcpy, Java, and the Windows Hypervisor Platform |
| `fonts`       | Iosevka Slab and Term Slab, for your user                                      |
| `terminal`    | Windows Terminal: Dracula, Iosevka Term Slab, Ubuntu as the default tab        |
| `assets`      | Wallpapers into `Pictures\wallpapers`                                          |
| `settings`    | Windows settings read from `config/cosmic/`: theme, accent, wallpaper, clock, keyboard, power |
| `system`      | Firewall rules for ssh and the dev server ports, on Windows and for WSL        |

**Restarts.** Turning on WSL needs a restart. `install.ps1` asks first, then a
scheduled task (`dotfiles-resume`) carries on with the same arguments when you
next sign in, and deletes itself.

**What connects the two sides:**

- **Two copies of the repo**, `~\dotfiles` on Windows and `~/dotfiles` in WSL,
  on the same branch. `update` pulls both.
- **SSH keys** are restored from Bitwarden in WSL, as on Linux. The `ssh` step
  copies them to Windows (it never overwrites a key that differs; `-Force`
  keeps the old one as `*.backup.<date>`). Run it again after `ssh-backup`
  brings in a new key.
- **Networking** is mirrored (`config/windows/wslconfig`): WSL shares Windows'
  addresses, so your phone reaches Metro in WSL, and WSL reaches Windows'
  services on `localhost`.
- **Android**: the emulator runs on Windows. In WSL, `ADB_SERVER_SOCKET` points
  `adb` (and Expo) at the Windows adb server.
- **Docker** is Docker CE inside WSL, not Docker Desktop. Portainer is still at
  https://localhost:9443.
- **VS Code** runs on Windows. Its WSL server gets the extensions when you first
  open a WSL folder (`code .` in WSL), then run `./install.sh vscode` there.
- In PowerShell, `pn`, `pnx`, `dc`, `ag`, `claude-work` and `ssh-backup` run in
  WSL, in the folder you are in.

`update` in PowerShell runs `winget upgrade --all`, updates the GitHub apps,
fonts and Android SDK, then runs `update` inside WSL.

Machine-local PowerShell settings go in `~\.pwsh.profile.ps1`, which is copied,
never linked or overwritten, like `~/.bash.profile`.

## Notes

- **COSMIC, not GNOME.** Pop!\_OS 24.04 ships COSMIC, which stores settings as a
  file tree under `~/.config/cosmic/` rather than in dconf. The GNOME Shell
  extensions, `dconf` dumps and Orchis/Tela theming this repo used to install
  no longer apply and have been removed. `scripts/setup-cosmic.sh` is a no-op
  outside a COSMIC session.
- **mise replaces nvm and rbenv.** One tool for every runtime, one shell hook,
  and it reads `.nvmrc`, `.ruby-version` and `.tool-versions` on `cd` — so the
  old `alias cd='cdnvm'` override is gone.
- **pnpm comes from mise, not node.** Node 25+ no longer bundles corepack, and
  global npm packages belong to one node version, so `update` moving node to a
  new major used to drop pnpm and every npm global. pnpm is now a standalone
  mise tool, and `scripts/install-npm-globals.sh` reinstalls
  `lists/npm-packages.txt` after every node upgrade.
- **Python tools go through pipx.** 24.04 marks the system interpreter
  PEP 668 externally-managed, so `pip install` into it is refused.
- `~/.bash.profile` is copied, not symlinked, and never overwritten. Put
  machine-local settings there; `.bashrc` sources it last.
- **Two flatpak remotes.** Most COSMIC applets are published to Pop's `cosmic`
  remote, not Flathub. Lines in `lists/flatpak-apps.txt` are `<app-id> [remote]`,
  defaulting to `flathub`.

## Reference

- [Browser extensions](./browser-extensions.md)
- [VS Code extensions](./vscode-extensions.md)

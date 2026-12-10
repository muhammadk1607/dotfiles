#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# Applications that are not in the Ubuntu archive and not on Flathub, so each
# needs its own upstream source.

step "Installing standalone applications"

# Inside WSL, Windows installs the desktop apps (install.ps1's apps step), so
# only the command-line tools are installed here: fastfetch and onefetch from
# GitHub, then Bun and Deno at the end of this script.
if is_wsl; then
	info "WSL: desktop apps come from the Windows side; installing CLI tools only"
	"$DOTFILES_ROOT/scripts/install-github-debs.sh" ||
		warn "Some GitHub release .debs failed to install"
fi

if ! is_wsl; then
## Slack — only versioned .deb downloads, but the package adds Slack's own apt
## source, so apt updates it from then on.
if have slack; then
	skip "slack"
else
	info "Installing Slack"
	version="$(curl -fsSL https://slack.com/downloads/linux | grep -Po -m 1 "(?<=Version )[0-9.]*" || true)"
	if [ -n "$version" ]; then
		install_deb_from_url "https://downloads.slack-edge.com/releases/linux/${version}/prod/x64/slack-desktop-${version}-amd64.deb" ||
			warn "Slack install failed"
	else
		warn "Could not determine the current Slack version — download it from https://slack.com/downloads/linux"
	fi
fi

## Zoom and the apps released as GitHub .debs (RustDesk, fastfetch, onefetch,
## rclone) have no apt source, so they get scripts that `update` can also run.
"$DOTFILES_ROOT/scripts/install-zoom.sh" || warn "Zoom install failed"
"$DOTFILES_ROOT/scripts/install-github-debs.sh" || warn "Some GitHub release .debs failed to install"

## AnyDesk — official apt repo, so it updates with everything else.
## Note: AnyDesk's screen capture is X11-oriented; under a Wayland session it
## may only share via the xdg-desktop-portal prompt, or need an Xorg login.
if have anydesk; then
	skip "anydesk"
else
	info "Installing AnyDesk"
	if add_apt_repo "anydesk" \
		"https://keys.anydesk.com/repos/DEB-GPG-KEY" \
		"deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/anydesk.gpg] http://deb.anydesk.com/ all main"; then
		apt_install anydesk || warn "AnyDesk install failed"
	else
		warn "Could not add the AnyDesk repository"
	fi
fi

## Spotifast and ZapFast — portable tarballs, so they get a script that
## `update` can also run.
"$DOTFILES_ROOT/scripts/install-portable-apps.sh" || warn "Spotifast or ZapFast failed to install"
fi # ! is_wsl

## Bun and Deno both append PATH lines to ~/.bashrc. That file is a symlink into
## this repo, and section 04 of .bashrc already puts both on PATH, so an append
## only duplicates those lines and hardcodes an absolute home directory into a
## tracked file. Deno takes a flag; Bun has none, so snapshot and restore.
preserve_bashrc() {
	bashrc_backup="$(mktemp)"
	[ -e "$HOME/.bashrc" ] && cp "$HOME/.bashrc" "$bashrc_backup"
}

restore_bashrc() {
	# cp through the symlink so the repo copy is what gets restored.
	if [ -s "$bashrc_backup" ] && ! cmp -s "$bashrc_backup" "$HOME/.bashrc"; then
		cp "$bashrc_backup" "$HOME/.bashrc"
		info "Reverted the PATH lines the installer appended to .bashrc"
	fi
	rm -f "$bashrc_backup"
}

## Bun
if have bun; then
	skip "bun"
else
	info "Installing Bun"
	preserve_bashrc
	curl -fsSL https://bun.sh/install | bash || warn "Bun install failed"
	restore_bashrc
fi

## Deno
if have deno; then
	skip "deno"
else
	info "Installing Deno"
	preserve_bashrc
	curl -fsSL https://deno.land/install.sh | sh -s -- -y --no-modify-path ||
		warn "Deno install failed"
	restore_bashrc
fi

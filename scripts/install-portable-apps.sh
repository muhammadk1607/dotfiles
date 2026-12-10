#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# Install or update Spotifast and ZapFast, which ship as portable tarballs on
# GitHub releases. They have no apt or Flathub source with updates, and their
# in-app updater can't be relied on, so `update` runs this too.
#
#   scripts/install-portable-apps.sh            install missing apps, update the rest
#   scripts/install-portable-apps.sh --update   only update apps already installed

parse_update_flag "$@"

# Inside WSL, Windows installs these (windows/scripts/install-apps.ps1).
is_wsl && exit 0

## install_portable_app <user/repo> <binary-name> — install the latest release
## tarball into ~/.local, unless that version is already there. The tarball's
## *-portable.txt marker must sit beside the binary, or the in-app updater
## refuses to run; the .deb and .flatpak releases have no update source at all.
## Returns 0 when it installed something, 1 on failure, 2 when nothing changed.
install_portable_app() {
	local repo="$1" name="$2"
	local bin="$HOME/.local/bin/$name"
	local installed='' tag tmp
	if [ -x "$bin" ]; then
		# `zapfast --version` prints "zapfast 0.21.0".
		installed="$("$bin" --version 2>/dev/null | awk '{print $2}')" || true
	elif [ "${UPDATE_ONLY:-false}" = true ]; then
		return 2
	fi

	tag="$(latest_git_release "$repo")" || return 1
	if [ -n "$installed" ] && [ "$installed" = "${tag#v}" ]; then
		skip "$name $installed"
		return 2
	fi
	if [ -n "$installed" ]; then
		info "Updating $name $installed → ${tag#v}"
	else
		info "Installing $name ${tag#v}"
	fi

	local archive="${name}-${tag}-x86_64-unknown-linux-gnu"
	local url="https://github.com/${repo}/releases/download/${tag}"
	tmp="$(mktemp -d)"
	# shellcheck disable=SC2064  # expand $tmp now, not at trap time
	trap "rm -rf '$tmp'" RETURN
	curl -fsSL "${url}/${archive}.tar.gz" -o "${tmp}/${archive}.tar.gz" || { err "Download failed: ${archive}.tar.gz"; return 1; }
	curl -fsSL "${url}/checksums.txt" -o "${tmp}/checksums.txt" || { err "Download failed: checksums.txt"; return 1; }
	(cd "$tmp" && grep " ${archive}.tar.gz\$" checksums.txt | sha256sum -c --quiet -) || { err "Checksum failed: ${archive}.tar.gz"; return 1; }
	tar xzf "${tmp}/${archive}.tar.gz" -C "$tmp" || return 1

	local src="${tmp}/${archive}"
	install -Dm755 "${src}/${name}" "$bin"
	install -Dm644 "${src}/${name}-portable.txt" "${bin}-portable.txt"
	install -Dm644 "${src}/packaging/icons/${name}.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/${name}.svg"
	# The launcher may not have ~/.local/bin on its PATH, so use the full path.
	mkdir -p "$HOME/.local/share/applications"
	sed -E "s|^Exec=${name}( \|\$)|Exec=\"${bin}\"\1|" "${src}/packaging/applications/${name}.desktop" >"$HOME/.local/share/applications/${name}.desktop"
	update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true

	# The running app keeps the old binary until it restarts.
	if [ -n "$installed" ] && pgrep -xu "$USER" "$name" >/dev/null; then
		warn "$name is running the old version: quit it from the tray and start it again"
	fi
}

## install_dracula_theme <binary-name> — add the palette from config/, and select
## it only on a machine with no settings yet, so a later choice in the app sticks.
## The apps ignore symlinked palettes, so this has to be a copy.
install_dracula_theme() {
	local name="$1"
	local dir="$HOME/.config/$name"
	install -d -m 700 "$dir" "$dir/themes"
	install -m 644 "$DOTFILES_ROOT/config/$name/themes/Dracula.json" "$dir/themes/Dracula.json"
	if [ ! -e "$dir/settings.json" ]; then
		echo '{ "custom_theme": "Dracula.json" }' >"$dir/settings.json"
		info "Selected the Dracula theme for $name"
	fi
}

step "Portable apps from GitHub releases"

status=0
for name in spotifast zapfast; do
	rc=0
	install_portable_app "crmne/$name" "$name" || rc=$?
	case "$rc" in
		0)
			# Open spotify: links in Spotifast.
			[ "$name" = spotifast ] && xdg-mime default spotifast.desktop x-scheme-handler/spotify
			;;
		1)
			warn "Could not install or update $name"
			status=1
			;;
	esac
	[ -x "$HOME/.local/bin/$name" ] && install_dracula_theme "$name"
done

exit "$status"

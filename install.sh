#!/usr/bin/env bash
set -euo pipefail
############################################################################
# Provisions a Pop!_OS 24.04 (COSMIC) machine from scratch, or the Ubuntu
# 24.04 inside WSL on Windows (install.ps1 runs it there for you).
#
# Every step is idempotent, so this is safe to re-run to pick up changes.
#
#   ./install.sh                 run everything
#   ./install.sh --list          show the available steps
#   ./install.sh dotfiles mise   run only the named steps
#   ./install.sh --skip docker   run everything except the named steps
############################################################################

# shellcheck source=SCRIPTDIR/lib/common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

# Ordered list of steps: <name>:<script>
STEPS=(
	"dotfiles:link-dotfiles.sh"
	"apt:install-apt.sh"
	"ssh-restore:restore-ssh.sh"
	"gh:install-gh.sh"
	"ssh:generate-ssh-key.sh"
	"mise:install-mise.sh"
	"docker:install-docker.sh"
	"portainer:install-portainer.sh"
	"vscode:install-vscode.sh"
	"claude:install-claude.sh"
	"whatsapp:setup-whatsapp-mcp.sh"
	"antigravity:install-antigravity.sh"
	"flatpak:install-flatpak.sh"
	"apps:install-apps.sh"
	"gdrive:setup-gdrive.sh"
	"android:setup-android.sh"
	"fonts:install-fonts.sh"
	"completions:install-completions.sh"
	"assets:move-assets.sh"
	"cosmic:setup-cosmic.sh"
	"system:setup-system.sh"
)

# Steps that only make sense on a Linux desktop. Inside WSL, Windows owns these
# (install.ps1 does the Windows version), so a WSL run skips them. Other steps
# trim their desktop parts themselves (see is_wsl in lib/common.sh).
WSL_SKIPPED_STEPS=(flatpak gdrive android fonts assets cosmic)

skipped_in_wsl() {
	local name="$1" entry
	for entry in "${WSL_SKIPPED_STEPS[@]}"; do
		[ "$entry" = "$name" ] && return 0
	done
	return 1
}

usage() {
	cat <<-EOF
	Usage: ./install.sh [--list] [--skip STEP]... [STEP...]

	With no arguments, every step runs in order.
	Naming steps runs only those. --skip excludes steps from a full run.

	Steps:
	EOF
	local entry note
	for entry in "${STEPS[@]}"; do
		note=''
		if is_wsl && skipped_in_wsl "${entry%%:*}"; then
			note='  (skipped in WSL: Windows does this)'
		fi
		printf '  %-12s %s%s\n' "${entry%%:*}" "scripts/${entry#*:}" "$note"
	done
}

selected=()
skipped=()

while [ $# -gt 0 ]; do
	case "$1" in
		-h | --help) usage; exit 0 ;;
		--list) usage; exit 0 ;;
		--skip)
			[ $# -ge 2 ] || die "--skip needs a step name"
			skipped+=("$2")
			shift 2
			;;
		-*) die "Unknown option: $1 (try --help)" ;;
		*) selected+=("$1"); shift ;;
	esac
done

# Validate names up front so a typo fails immediately rather than 20 minutes in.
known_step() {
	local entry
	for entry in "${STEPS[@]}"; do
		[ "${entry%%:*}" = "$1" ] && return 0
	done
	return 1
}
for name in "${selected[@]}" "${skipped[@]}"; do
	known_step "$name" || die "Unknown step: $name (try --list)"
done

wants() {
	local name="$1" entry
	for entry in "${skipped[@]}"; do
		[ "$entry" = "$name" ] && return 1
	done
	[ ${#selected[@]} -eq 0 ] && return 0
	for entry in "${selected[@]}"; do
		[ "$entry" = "$name" ] && return 0
	done
	return 1
}

require_not_root
have curl || sudo apt-get install -y curl
keep_sudo_alive

failed=()
for entry in "${STEPS[@]}"; do
	name="${entry%%:*}"
	script="${entry#*:}"
	wants "$name" || continue
	if is_wsl && skipped_in_wsl "$name"; then
		info "Skipping '$name' in WSL: the Windows side does this (install.ps1)"
		continue
	fi

	if ! "$DOTFILES_ROOT/scripts/$script"; then
		err "Step '$name' failed"
		failed+=("$name")
	fi
done

echo
if [ ${#failed[@]} -gt 0 ]; then
	err "Finished with failures in: ${failed[*]}"
	err "Re-run just those with: ./install.sh ${failed[*]}"
	exit 1
fi

step "Done"
info "Open a new shell (or 'exec bash') to pick up the new environment."
if ! id -nG "$USER" | grep -qw docker; then
	info "Log out and back in to activate docker group membership."
fi

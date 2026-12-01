#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

# Installs every extension in lists/vscode-extensions.txt.
# Regenerate that list from the running editor with:
#   ./scripts/export-vscode-extensions.sh

step "Installing VS Code extensions"

code=(code)
if is_wsl; then
	# `code` in WSL is the Windows editor, which installs into Windows. The WSL
	# side's extensions live in VS Code's server, which only exists once VS
	# Code has opened a WSL folder; its own CLI installs into it.
	server="$(compgen -G "$HOME/.vscode-server/bin/*/bin/code-server" | while read -r f; do
		printf '%s\t%s\n' "$(stat -c %Y "$f")" "$f"
	done | sort -rn | head -1 | cut -f2 || true)"
	if [ -z "$server" ]; then
		warn "VS Code hasn't connected to WSL yet. Run 'code .' here once, then: ./install.sh vscode"
		exit 0
	fi
	code=("$server")
elif ! have code; then
	warn "code is not on PATH; skipping extensions"
	exit 0
fi

# Compare case-insensitively: the marketplace treats publisher.name that way,
# and `code --list-extensions` casing does not always match the list file.
installed="$("${code[@]}" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]')"

while read -r extension; do
	if grep -qxF "$(tr '[:upper:]' '[:lower:]' <<<"$extension")" <<<"$installed"; then
		continue
	fi
	info "Installing $extension"
	"${code[@]}" --install-extension "$extension" --force >/dev/null ||
		warn "Could not install $extension"
done < <(read_list "$DOTFILES_ROOT/lists/vscode-extensions.txt")

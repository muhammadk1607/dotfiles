#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

step "Installing Claude Code CLI"

if have claude; then
	skip "claude"
else
	# The native installer needs no Node.js/npm and keeps itself updated,
	# unlike the `npm install -g @anthropic-ai/claude-code` alternative.
	curl -fsSL https://claude.ai/install.sh | bash
fi

# The installer puts the binary under ~/.local/bin, which isn't on PATH yet
# in this non-interactive script (only .bashrc adds it, for login shells).
export PATH="$HOME/.local/bin:$PATH"

step "Setting up Claude Desktop"

if is_wsl; then
	info "WSL: Claude Desktop is installed on the Windows side"
elif have claude-desktop; then
	skip "claude-desktop"
else
	add_apt_repo "claude-desktop" \
		"https://downloads.claude.ai/claude-desktop/key.asc" \
		"deb [signed-by=/etc/apt/keyrings/claude-desktop.gpg] https://downloads.claude.ai/claude-desktop/apt/stable stable main"
	apt_install claude-desktop
fi

# Plugins go to both Claude Code accounts: the default one and `claude-work`
# (see .bashrc).
CLAUDE_CONFIG_DIRS=("" "$HOME/.claude-work")

# From Claude Code's own "claude-plugins-official" marketplace, which it adds
# by itself on first use.
OFFICIAL_PLUGINS=(mattpocock-skills modern-web-guidance)

# My private muhammadk1607/skills repo, cloned over SSH (the ssh step
# registers the key with GitHub).
SKILLS_MARKETPLACE_URL="git@github.com:muhammadk1607/skills.git"

# Runs claude for the account whose config dir is $config_dir (empty: default).
cl() {
	if [ -n "$config_dir" ]; then
		CLAUDE_CONFIG_DIR="$config_dir" claude "$@"
	else
		claude "$@"
	fi
}

# install_plugin <plugin> <marketplace>
install_plugin() {
	if cl plugin list --json 2>/dev/null | grep -q "\"$1@$2\""; then
		skip "$1 plugin ($account)"
	else
		cl plugin install "$1@$2" --yes ||
			warn "Could not install the $1 plugin for $account"
	fi
}

step "Installing Claude Code plugins"

if ! have claude; then
	warn "claude is not on PATH; skipping the plugins"
else
	for config_dir in "${CLAUDE_CONFIG_DIRS[@]}"; do
		account="${config_dir:+claude-work}"
		account="${account:-claude}"
		[ -z "$config_dir" ] || mkdir -p "$config_dir"

		for plugin in "${OFFICIAL_PLUGINS[@]}"; do
			install_plugin "$plugin" claude-plugins-official
		done

		if ! cl plugin marketplace list --json 2>/dev/null | grep -q '"muhammad-skills"' &&
			! cl plugin marketplace add "$SKILLS_MARKETPLACE_URL"; then
			warn "Could not add the muhammad-skills marketplace for $account"
			continue
		fi
		install_plugin muhammad-skills muhammad-skills
	done
fi

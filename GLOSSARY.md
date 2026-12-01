# Glossary

**Platform** — An operating system this repo sets up: Linux (Pop!_OS with COSMIC) or Windows 11.

**Host** — On Windows, Windows itself, as opposed to the Linux running inside it under WSL. Desktop apps, fonts, wallpapers and system settings belong to the Host.

**WSL side** — The Linux running inside WSL on a Windows machine. Development tools and the shell setup belong here, and it is set up the same way as a Linux machine, minus anything that needs a desktop.

**Step** — One named, independently runnable part of the setup, such as `vscode` or `fonts`. Running a step again changes nothing that is already in place. A step with the same purpose has the same name on every Platform.

**Shared list** — A list of things to install or apply that is identical on every Platform (for example, VS Code extensions). Kept once, used by both.

**Platform list** — A list that only makes sense on one Platform (for example, apt packages or winget packages).

**Bootstrap** — The one-line start on a fresh Windows machine: it gets the bare minimum needed to fetch the repo, then hands over to the installer.

**Resume** — Continuing an install automatically after a restart it needed, with the same choices of Steps as before.

**Update** — Bring everything already installed up to date without installing anything new. Every Platform has its own `update` command.

#!/usr/bin/env bash
# Install the locally built package on this machine and sanity-check it.
#
#   sudo bash scripts/install-local.sh
#
# Verifies the .deb against dist/SHA256SUMS, installs it with dpkg and
# prints the bundled Neovim version.  Your existing /usr/bin/nvim and your
# per-user state (~/.local/state/nvim-forge, ...) are not touched.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEB=$(find "$ROOT/dist" -maxdepth 1 -name 'nvim-forge_*_amd64.deb' \
  -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -n1 | cut -d' ' -f2-)

[[ -n "$DEB" && -f "$DEB" ]] ||
  { echo "missing dist/nvim-forge_*_amd64.deb -- run scripts/build-deb.sh first" >&2; exit 1; }

echo "==> verifying checksum"
(cd "$ROOT/dist" && sha256sum -c SHA256SUMS)

echo "==> installing $DEB"
dpkg -i "$DEB"

echo
echo "==> installed version: $(dpkg-query -W -f='${Version}' nvim-forge)"
"/usr/bin/nvim-forge" --version | head -1
echo
echo "Launch it with: nvim-forge [file]"
echo "The file explorer opens automatically (toggle: Space+e, disable: NVF_NO_TREE=1)."
echo
echo "If a terminal was already open during the install, restart it first"
echo "(GNOME Terminal: close all windows) so it reloads the icon font."

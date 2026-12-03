#!/bin/sh
# Installs seshka on Linux: one file, into ~/.local/bin. Run it again to update.
#
#   curl -fsSL https://seshka.dev/install.sh | sh
#
# SESHKA_BIN_DIR names another folder to put it in.
set -eu

case "$(uname -s)" in
    Linux) ;;
    Darwin) echo "On a Mac seshka is a menu bar app. Download it from https://seshka.dev" >&2; exit 1 ;;
    *) echo "seshka runs on Linux and macOS, not on $(uname -s)." >&2; exit 1 ;;
esac
case "$(uname -m)" in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) echo "There is no seshka for $(uname -m) yet: only x86-64 and arm64." >&2; exit 1 ;;
esac

from=${SESHKA_DOWNLOADS:-https://seshka.dev/download}
folder=${SESHKA_BIN_DIR:-$HOME/.local/bin}
name="seshka-linux-$arch.gz"

fetch() {  # fetch <url> <file>
    if command -v curl >/dev/null 2>&1; then curl -fsSL "$1" -o "$2"
    elif command -v wget >/dev/null 2>&1; then wget -q "$1" -O "$2"
    else echo "This needs curl or wget." >&2; exit 1; fi
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch "$from/$name" "$work/seshka.gz"
fetch "$from/$name.sha256" "$work/sum"
# What arrived must be what was published.
if command -v sha256sum >/dev/null 2>&1; then
    [ "$(sha256sum "$work/seshka.gz" | cut -d' ' -f1)" = "$(cut -d' ' -f1 "$work/sum")" ] || {
        echo "The download does not match its checksum. Nothing was installed." >&2
        exit 1
    }
fi
gunzip "$work/seshka.gz"
chmod +x "$work/seshka"
mkdir -p "$folder"
mv "$work/seshka" "$folder/seshka"

echo "Installed $("$folder/seshka" version) in $folder"
case ":$PATH:" in
    *":$folder:"*) ;;
    *) echo "$folder is not on your PATH. Add this to your shell's start-up file:  export PATH=\"$folder:\$PATH\"" ;;
esac
echo "Run 'seshka' to see what closed sessions left running, 'seshka help' for the rest."
echo "To keep it watching in the background: seshka service install"

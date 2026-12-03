# What both hooks need: a value out of the JSON Claude Code hands a hook, and where seshka keeps its files.
# Read into the hook with `.`, after the hook has put its input in $input.

# One string of the input, by its name: with plutil on a Mac, with jq where there is one, and otherwise
# by its shape, which is enough for the plain names and paths asked for here.
field() {
    if [ -x /usr/bin/plutil ]; then
        printf '%s' "$input" | /usr/bin/plutil -extract "$1" raw -o - - 2>/dev/null
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$input" | jq -r --arg name "$1" '.[$name] // empty' 2>/dev/null
    else
        printf '%s' "$input" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"\\]*\)".*/\1/p' | head -1
    fi
}

# On a Mac the app's folder; on Linux where programs keep their data.
case "$(uname -s)" in
    Darwin) data="$HOME/Library/Application Support/Seshka" ;;
    *) data="${XDG_DATA_HOME:-$HOME/.local/share}/seshka" ;;
esac

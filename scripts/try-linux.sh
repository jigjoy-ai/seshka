#!/bin/sh
# Tries a Linux build of seshka inside a container, against a stand-in for Claude Code: a process
# named `claude` that leaves the record a session leaves and starts a server with a session's marks.
# It checks what seshka lists while the stand-in runs, after it is gone, and after cleaning up.
#
#   docker run --rm -v "$PWD/dist/linux":/dist:ro -v "$PWD/scripts":/scripts:ro -v "$PWD/claude-plugin":/plugin:ro \
#       <image> sh /scripts/try-linux.sh
#
# Needs bash or dash, to copy as a program named claude, and nc (busybox) or perl for something that
# listens on a port. On Alpine: apk add bash.
set -u
case "$(uname -m)" in x86_64) arch=x86_64 ;; *) arch=aarch64 ;; esac
seshka=/dist/seshka-linux-$arch
session=3fa81c20-0000-4000-8000-00000000abcd
port=8799
failed=0
check() {  # check <what> <text> <expected pattern>
    if printf '%s' "$2" | grep -Eq "$3"; then echo "ok    $1"; else echo "FAIL  $1"; echo "      wanted: $3"; printf '%s\n' "$2" | sed 's/^/      | /'; failed=1; fi
}

export HOME=/root
mkdir -p "$HOME/.claude/sessions" "$HOME/shop" && cd "$HOME/shop"
check "before anything is cleaned up there is nothing to sum up" "$("$seshka" recap 2>&1)" "cleaned up nothing yet"
echo "== $("$seshka" version) on $(. /etc/os-release && echo "$PRETTY_NAME"), $(uname -m)"

if command -v perl >/dev/null 2>&1; then
    # No dollar sign in it: it passes through two shells on its way.
    listen="exec perl -MIO::Socket::INET -e '@s=(IO::Socket::INET->new(Listen=>5,LocalPort=>$port,ReuseAddr=>1)) or die; sleep 900'"
else
    listen="exec nc -lk -p $port"
fi
# The stand-in: named claude, it starts a server the way Claude Code starts a command (marked with the
# session, in a process group of its own), then waits as an open session does.
cat > /tmp/standin.sh <<EOF
CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=$session CLAUDE_PID=\$\$ setsid sh -c "$listen" &
sleep 900
EOF
# A program named claude: a copy of the shell under that name. busybox will not run under another name.
shell=$(command -v bash || command -v dash) || { echo "FAIL  this needs bash or dash"; exit 1; }
mkdir -p /tmp/bin && cp "$shell" /tmp/bin/claude
/tmp/bin/claude /tmp/standin.sh &
claude=$!
sleep 1
[ -d "/proc/$claude" ] || { echo "FAIL  the stand-in did not start"; exit 1; }
now=$(($(date +%s) * 1000))
printf '{"pid":%s,"sessionId":"%s","cwd":"%s","startedAt":%s,"status":"idle","statusUpdatedAt":%s}\n' \
    "$claude" "$session" "$HOME/shop" "$now" "$now" > "$HOME/.claude/sessions/$claude.json"
sleep 2

out=$("$seshka" --list 2>&1)
check "an open session is found, with its record" "$out" "sessions: 1"
check "it is read as waiting" "$out" "$claude.claude.idle"
check "what it started counts as the session's, not as left behind" "$out" "orphans: 0"
check "the server is listed with its port" "$out" ":$port"
out=$("$seshka" 2>&1)
check "the report names the open session" "$out" "Open sessions: 1"

# The session closes. What it started lives on.
kill "$claude"; sleep 2
out=$("$seshka" 2>&1)
check "the server is now left running by a closed session" "$out" "Left running by closed sessions: 1 process"
check "with its port" "$out" ":$port"
out=$("$seshka" --leftovers --here 2>&1)
check "it is found by the folder it runs in" "$out" "1 process left running .* in ~/shop"

"$seshka" protect "$port" >/dev/null
out=$("$seshka" clean 2>&1)
check "a protected process is left alone" "$out" "protected, left alone"
out=$("$seshka" unprotect "$port" 2>&1)
check "the protected word can be taken back" "$out" "limactl\"$"
out=$("$seshka" clean 2>&1)
check "clean kills it" "$out" "Killed 1 of 1 process"
out=$("$seshka" 2>&1)
check "nothing is left" "$out" "Nothing is left running"

# The service: told by the plugin that a session ended, it kills what the session left.
/tmp/bin/claude /tmp/standin.sh &
claude=$!
sleep 1
"$seshka" watch --clean-ended --every 1 > /tmp/watch.log 2>&1 &
watch=$!
sleep 2
kill "$claude"
sleep 3
data="${XDG_DATA_HOME:-$HOME/.local/share}/seshka"
check "it keeps the list the plugin reads" "$(ls "$data")" "leftovers.tsv"
# The plugin's own scripts, given what Claude Code gives a hook.
out=$(printf '{"session_id":"11111111-0000-4000-8000-000000000000","cwd":"%s","hook_event_name":"SessionStart"}' "$HOME/shop" | sh /plugin/hooks/session-start.sh 2>&1)
check "a new session is told what was left in its folder" "$out" "seshka: 1 process is still running in this folder"
check "with the port it holds" "$out" "port $port"
printf '{"session_id":"%s","cwd":"%s","reason":"clear"}' "$session" "$HOME/shop" | sh /plugin/hooks/session-end.sh
check "/clear is not the end of a session" "ended: $(ls "$data/ended" 2>/dev/null | wc -l | tr -d ' ')" "ended: 0"
printf '{"session_id":"%s","cwd":"%s","reason":"exit"}' "$session" "$HOME/shop" | sh /plugin/hooks/session-end.sh
sleep 5
out=$(cat /tmp/watch.log)
check "the service cleans up when the plugin says a session ended" "$out" "ended: killed 1 process"
kill "$watch"
out=$(SESHKA_BIN="$seshka" sh /plugin/bin/seshka --leftovers 2>&1)
check "the plugin's command finds the program" "$out" "Nothing is left running"
out=$(HOME=/nowhere sh /plugin/bin/seshka --leftovers 2>&1)
check "and says how to install it when it is missing" "$out" "seshka is not installed"

# Ending an open session, by hand and by the service when it has waited too long.
/tmp/bin/claude /tmp/standin.sh &
claude=$!
sleep 1
record() {  # record <how long ago it last did something, in seconds>
    now=$(($(date +%s) * 1000))
    printf '{"pid":%s,"sessionId":"%s","cwd":"%s","startedAt":%s,"status":"idle","statusUpdatedAt":%s}\n' \
        "$claude" "$session" "$HOME/shop" "$now" "$((now - $1 * 1000))" > "$HOME/.claude/sessions/$claude.json"
}
record 0
out=$("$seshka" end "$claude" 2>&1)
check "an open session is ended" "$out" "^Ended "
check "with the command that resumes it" "$out" "Resume it: cd .*shop.* && claude --resume $session"
check "what it had running went with it" "$("$seshka" 2>&1)" "Nothing is left running"
check "it is kept in the list of ended sessions" "$("$seshka" ended 2>&1)" "claude --resume $session"

/tmp/bin/claude /tmp/standin.sh &
claude=$!
sleep 1
record 7200
"$seshka" watch --end-idle 60 --every 1 > /tmp/watch.log 2>&1 &
watch=$!
sleep 6
kill "$watch"
check "the service ends a session idle past the limit" "$(cat /tmp/watch.log)" "^Ended .*idle for 2h"
check "and nothing of it is left" "$("$seshka" 2>&1)" "^Nothing is left running"

# Left on its own: the service kills what closed sessions left, with no plugin to tell it anything.
/tmp/bin/claude /tmp/standin.sh &
claude=$!
sleep 1
kill "$claude"; sleep 1
"$seshka" watch --clean-leftovers 1 --every 1 > /tmp/watch.log 2>&1 &
watch=$!
sleep 4
kill "$watch"
check "what was left is given the time it was promised" "$("$seshka" 2>&1)" "Left running by closed sessions: 1 process"
"$seshka" protect "$port" >/dev/null
"$seshka" watch --clean-leftovers 0 --every 1 > /tmp/watch.log 2>&1 &
watch=$!
sleep 4
check "the service leaves a protected process alone" "$("$seshka" 2>&1)" "Left running by closed sessions: 1 process"
"$seshka" unprotect "$port" >/dev/null
sleep 4
kill "$watch"
check "the service kills what closed sessions left running" "$(cat /tmp/watch.log)" "is closed: killed 1 process"
check "and it is gone" "$("$seshka" 2>&1)" "^Nothing is left running"
out=$("$seshka" watch --clean-leftovers 2>&1; echo "exit $?")
check "an option that kills is not guessed at" "$out" "needs a number of minutes"

out=$("$seshka" recap 2>&1)
check "the recap is of today" "$out" "^seshka, today:"
check "it counts the processes killed" "$out" " [0-9]+  processes killed"
check "and the sessions ended, with how many on its own" "$out" " 2  sessions ended \\(1 automatically\\)"

out=$("$seshka" disk 2>&1; echo "exit $?")
check "the disk command runs" "$out" "exit 0"
[ "$failed" = 0 ] && echo "== all passed" || echo "== SOMETHING FAILED"
exit "$failed"

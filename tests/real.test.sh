#!/usr/bin/env bash
# lib/real.sh, the TOUR_REAL_UNCHANGED check (a tour must not change your real files): it fails a run on a real leak, and only warns when the same
# app is also running outside the session (that process, not the session, may have written the file). The "outside" app is a copy of bash that waits in a child sleep (a copy of sleep fails on a multicall coreutils, as on CI).
source "$(dirname "$0")/lib.sh"
# shellcheck source=../lib/real.sh
source "$KIT/lib/real.sh"

REAL_HOME=$WORK/home; TMP=$WORK/tmp
mkdir -p "$REAL_HOME/.cache/myapp" "$REAL_HOME/.config/myapp" "$TMP" "$WORK/app/bin"
cp "$(command -v bash)" "$WORK/app/bin/myapp"
prog=$WORK/app/bin/myapp
TOUR_REAL_UNCHANGED=(.cache/myapp .config/myapp)
echo a >"$REAL_HOME/.cache/myapp/qml.cache"; echo a >"$REAL_HOME/.config/myapp/settings"

fresh() { rm -f "$TMP"/real.*; unset REAL_OUTSIDE; }
touch_listed() { sleep 0.01; echo changed >>"$REAL_HOME/.cache/myapp/qml.cache"; }
outside=""
start_outside() { "$prog" -c 'sleep 30; :' & outside=$!; }
stop_outside() { [[ -n $outside ]] && kill "$outside" 2>/dev/null; wait "$outside" 2>/dev/null; outside=""; return 0; }
trap 'stop_outside; rm -rf "$WORK"' EXIT

# --- nothing changes
fresh; real_start "$prog" 2>"$WORK/err"
check "untouched files pass" real_verify "$prog" 2>"$WORK/err"
check "untouched files say so" grep -q "unchanged" "$WORK/err"

# --- a leak with no outside instance fails
fresh; real_start "$prog" 2>"$WORK/err"; touch_listed
real_verify "$prog" 2>"$WORK/err"; rc=$?
check "a leak with no outside instance fails (rc 1)" test "$rc" -eq 1
check "the failure names the file" grep -q "qml.cache" "$WORK/err"

# --- the app also runs outside the session
fresh; start_outside
real_start "$prog" 2>"$WORK/err"
check "an outside instance is said before recording" grep -q "also running outside" "$WORK/err"
touch_listed
real_verify "$prog" 2>"$WORK/err"; rc=$?
check "a change with an outside instance is a warning, not a failure (rc 0)" test "$rc" -eq 0
check "the warning names the file and says who may have written it" bash -c 'grep -q qml.cache "$1" && grep -q "WARNING" "$1"' _ "$WORK/err"
stop_outside

# --- the outside instance started during the recording
fresh; real_start "$prog" 2>/dev/null; start_outside; touch_listed
real_verify "$prog" 2>/dev/null; rc=$?
check "an instance seen only at the end counts too" test "$rc" -eq 0
stop_outside

# --- another program does not count, and no program (a plugin tour) never downgrades
fresh; cp "$prog" "$WORK/other"; "$WORK/other" -c 'sleep 30; :' & other=$!
real_start "$prog" 2>/dev/null; touch_listed
real_verify "$prog" 2>/dev/null; rc=$?
check "a different program running does not excuse a leak" test "$rc" -eq 1
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
fresh; start_outside; real_start "" 2>/dev/null; touch_listed
real_verify "" 2>/dev/null; rc=$?
check "with no app program (a plugin tour) a leak always fails" test "$rc" -eq 1
stop_outside

# --- an app that is a script is found through its interpreter's argument
not_running() { ! real_app_outside "$1"; }
printf '#!/bin/sh\nsleep 30\n' >"$WORK/app/bin/wrap"; chmod +x "$WORK/app/bin/wrap"
"$WORK/app/bin/wrap" & outside=$!
sleep 0.3
check "an app run through a script is found" real_app_outside "$WORK/app/bin/wrap"
stop_outside
check "a program that is not running is not found" not_running "$WORK/app/bin/wrap"
finish

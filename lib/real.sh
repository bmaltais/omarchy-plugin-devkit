# shellcheck shell=bash
# The TOUR_REAL_UNCHANGED check, sourced by bin/tour: the proof that a recording changed nothing of yours.
#
# Each listed path under your real $HOME is fingerprinted (file name, size, modification time) before the sandbox exists and again once
# the session is gone. A difference fails the run, except when the app (DEVKIT_APP_CMD) is also running outside the session: then the
# real instance may have written the file (Fugue rewrites its QML cache under ~/.cache/fugue while it runs), so the check cannot tell a
# leak from that, and it warns instead. A plugin tour has no app program, so it never gets that exception.
#
# Needs: REAL_HOME, TMP (a folder for the two fingerprints) and TOUR_REAL_UNCHANGED set. Both entry points take PROGRAM, the app's
# absolute path (empty for a plugin).

# A fingerprint of each path, never crossing into another filesystem, so a mount is not walked.
real_listing() {
  local p
  for p in "${TOUR_REAL_UNCHANGED[@]}"; do
    find "$REAL_HOME/$p" -xdev -type f -printf '%p %s %T@\n' 2>/dev/null
  done | sort
}

# real_app_outside PROGRAM: succeeds when a process of yours runs PROGRAM, as itself or as the script an interpreter runs (its first
# two words are the path).
real_app_outside() {
  local prog d exe a0 a1
  prog=$(readlink -f "$1" 2>/dev/null) && [[ -n $prog ]] || return 1
  for d in /proc/[0-9]*; do
    [[ -O $d ]] || continue
    exe=$(readlink "$d/exe" 2>/dev/null) || continue
    [[ $exe == "$prog" ]] && return 0
    { IFS= read -r -d '' a0; IFS= read -r -d '' a1; } <"$d/cmdline" 2>/dev/null
    [[ ${a0:-} == "$prog" || ${a1:-} == "$prog" ]] && return 0
  done
  return 1
}

# real_start PROGRAM: take the "before" fingerprint, and say so now, not after the recording, when the app is already running.
real_start() {
  REAL_OUTSIDE=0
  ((${#TOUR_REAL_UNCHANGED[@]} > 0)) || return 0
  real_listing >"$TMP/real.before"
  if [[ -n $1 ]] && real_app_outside "$1"; then
    REAL_OUTSIDE=1
    echo "tour: note: $(basename "$1") is also running outside this session, and may rewrite its own files under TOUR_REAL_UNCHANGED (e.g. a cache)." >&2
    echo "      A change there is then reported as a warning, not a failure, because the check cannot tell who wrote it. Close the app for a strict run," >&2
    echo "      and list only folders the app does not write while it runs (docs/recording-tours.md#what-to-list-in-tour_real_unchanged)." >&2
  fi
}

# real_verify PROGRAM: compare. Returns 1 for a change nobody else could have made; a change that the outside instance may have made is a warning.
real_verify() {
  ((${#TOUR_REAL_UNCHANGED[@]} > 0)) || return 0
  real_listing >"$TMP/real.after"
  if cmp -s "$TMP/real.before" "$TMP/real.after"; then
    echo "tour: your real files are unchanged ($(wc -l <"$TMP/real.after") checked)" >&2
    return 0
  fi
  local diffs
  diffs=$(diff "$TMP/real.before" "$TMP/real.after" | grep '^[<>]' | cut -c1-200 | head -10 | sed 's/^/        /')
  if ((REAL_OUTSIDE)) || { [[ -n $1 ]] && real_app_outside "$1"; }; then
    printf 'tour: WARNING, files under TOUR_REAL_UNCHANGED changed, and %s is also running outside the session, so it may have written them:\n%s\n' "$(basename "$1")" "$diffs" >&2
    return 0
  fi
  printf 'tour: FAILED, the tour changed files of yours (TOUR_REAL_UNCHANGED):\n%s\n' "$diffs" >&2
  return 1
}

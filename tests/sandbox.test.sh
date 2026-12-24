#!/usr/bin/env bash
# The sandbox home (sandbox_build) cannot reach the real one: the Omarchy state the shell reads is a COPY (a conf that writes into
# `current` changes the sandbox, not the real folder, #23), no symlink the kit copies points into the real home, and the session's
# environment has no QT_QPA_PLATFORMTHEME of the caller's (#22). A scratch folder stands in for the real home; no compositor is needed.
source "$(dirname "$0")/lib.sh"
# shellcheck source=../lib/config.sh
source "$KIT/lib/config.sh"

app=$WORK/MyApp; mkdir -p "$app/bin"
printf '#!/bin/sh\nexit 0\n' >"$app/bin/myapp"; chmod +x "$app/bin/myapp"
printf '# shellcheck shell=bash\nDEVKIT_APP_CMD=(bin/myapp)\n' >"$app/devkit.conf"
TMP=$WORK/tmp; mkdir -p "$TMP"
W=1280; H=800
# shellcheck source=../lib/session.sh
source "$KIT/lib/session.sh"
DEVKIT_APP_ROOT=$app devkit_load_config
vptr_build() { :; }

# --- a scratch "real" home, laid out as an Omarchy user's: the state the shell reads, themes with links into the home
real=$WORK/realhome
cur=$real/.local/state/omarchy/current
mkdir -p "$cur/theme/backgrounds" "$real/.config/omarchy/themes/alpine" "$real/.config/omarchy/themes/macos" "$real/omarchy/themes/nord"
echo 'bg = "#112233"' >"$cur/theme/colors.toml"
echo 'a theme file' >"$cur/theme/kitty.conf"
echo alpine >"$cur/theme.name"
echo 'rev 1' >"$cur/icons.revision"
echo png >"$cur/theme/backgrounds/one.png"
ln -s "$cur/theme/backgrounds/one.png" "$cur/background"
echo prev >"$real/.config/omarchy/themes/alpine/preview.png"
ln -s "$real/.config/omarchy/themes/alpine/preview.png" "$real/.config/omarchy/themes/macos/preview.png"
echo prev >"$real/omarchy/themes/nord/preview.png"
ln -s "$real/omarchy/themes/nord/preview.png" "$real/.config/omarchy/themes/alpine/nord.png"
ln -s "$real/omarchy/themes" "$real/.config/omarchy/themes/dirlink"
ln -s /usr/share "$real/.config/omarchy/themes/system"
# A fingerprint of the whole tree: every file's checksum, every link and its target, every folder.
fingerprint() { ( cd "$1" && find . -type f -print0 | sort -z | xargs -0 sha256sum; find . \( -type l -printf '%p -> %l\n' -o -type d -printf '%p/\n' \) | sort ); }
before=$(fingerprint "$real")

build() { rm -rf "$NEST"; mkdir -p "$NEST"; ( HOME=$real; sandbox_build ) >/dev/null 2>&1; }
build
scur=$NEST_HOME/.local/state/omarchy/current

check "state: current is a real folder in the sandbox, not a link" bash -c '[[ -d $1 && ! -L $1 ]]' _ "$scur"
check "state: the theme files are copied" test "$(<"$scur/theme/colors.toml")" = 'bg = "#112233"'
check "state: theme.name and icons.revision are copied" bash -c '[[ $(<"$1/theme.name") == alpine && $(<"$1/icons.revision") == "rev 1" ]]' _ "$scur"
check "state: the background link points into the sandbox's copy" test "$(readlink "$scur/background")" = "$scur/theme/backgrounds/one.png"
check "state: the background still resolves" test "$(<"$scur/background")" = png

# Every link the kit copied into the sandbox, whose target is in the real home: none.
real_links() { find "$NEST_HOME" -type l -printf '%l\n' | grep -F "$real/" || true; }
check "no copied symlink points into the real home" test -z "$(real_links)"
check "a theme preview link now points into the sandbox's copy" test "$(readlink "$NEST_HOME/.config/omarchy/themes/macos/preview.png")" = "$NEST_HOME/.config/omarchy/themes/alpine/preview.png"
check "a link to a file outside the copies is replaced by a copy of the file" bash -c '[[ ! -L $1 && $(<"$1") == prev ]]' _ "$NEST_HOME/.config/omarchy/themes/alpine/nord.png"
check "a link to a folder outside the copies is removed" test ! -e "$NEST_HOME/.config/omarchy/themes/dirlink" -a ! -L "$NEST_HOME/.config/omarchy/themes/dirlink"
check "a link outside the home (system data) stays" test "$(readlink "$NEST_HOME/.config/omarchy/themes/system")" = /usr/share

# --- a devkit conf that writes into current, the way omadows' did: rm -rf theme, cp, echo > theme.name, a write through the background link
conf_writes() {
  local current=$HOME/.local/state/omarchy/current
  echo overwritten >"$current/background"
  rm -rf "${current:?}/theme"
  mkdir -p "$current/theme"
  cp "$WORK/new-colors.toml" "$current/theme/colors.toml"
  echo changed >"$current/theme.name"
  echo "rev 2" >"$current/icons.revision"
}
echo 'bg = "#ffffff"' >"$WORK/new-colors.toml"
( HOME=$NEST_HOME; conf_writes )
check "conf: what it wrote is in the sandbox's current" bash -c '[[ $(<"$1/theme.name") == changed && $(<"$1/theme/colors.toml") == *ffffff* ]]' _ "$scur"
check "conf: the real current is byte-identical (files, links, folders)" test "$(fingerprint "$real")" = "$before"
check "conf: the real background file was not written through the link" test "$(<"$cur/theme/backgrounds/one.png")" = png

# --- no real current at all: nothing is built there, and the session still builds
mv "$real/.local/state/omarchy/current" "$WORK/current.away"
build
check "state: with no real current the sandbox has none and builds" test -d "$NEST_HOME" -a ! -e "$scur"
mv "$WORK/current.away" "$real/.local/state/omarchy/current"

# --- an app's TOUR_SANDBOX_COPY: its links are its own; one into the home is repointed when its target is copied too, else reported
TOUR_SANDBOX_COPY=(.config/tool)
mkdir -p "$real/.config/tool/sub"
echo cfg >"$real/.config/tool/sub/a"
ln -s "$real/.config/tool/sub/a" "$real/.config/tool/inner"
ln -s "$real/.config/other" "$real/.config/tool/outer"
out=$( ( rm -rf "$NEST"; mkdir -p "$NEST"; HOME=$real; sandbox_build ) 2>&1 )
check "copy: a link whose target is copied too points into the sandbox" test "$(readlink "$NEST_HOME/.config/tool/inner")" = "$NEST_HOME/.config/tool/sub/a"
check "copy: a link whose target is not copied is reported, and kept" bash -c '[[ $1 == *".config/tool/outer is a link into your real home"* ]] && [[ -L $2 ]]' _ "$out" "$NEST_HOME/.config/tool/outer"
check "copy: the real folder is still byte-identical" bash -c '[[ -f $1/.config/tool/sub/a && $(<"$1/.config/tool/sub/a") == cfg ]]' _ "$real"
TOUR_SANDBOX_COPY=()

# --- #22: the session's environment has no QT_QPA_PLATFORMTHEME of the caller's
env_of() { # a sandbox_enter in a subshell that was given QT_QPA_PLATFORMTHEME=qtengine, then what a child of it sees
  ( export QT_QPA_PLATFORMTHEME=qtengine QT_STYLE_OVERRIDE=kvantum; "$@"; sandbox_enter; env )
}
out=$(env_of true)
check "env: the session's shell does not get QT_QPA_PLATFORMTHEME" bash -c '! grep -q "^QT_QPA_PLATFORMTHEME=" <<<"$1"' _ "$out"
check "env: only that one is cleared (the style variables are left alone)" grep -qx 'QT_STYLE_OVERRIDE=kvantum' <<<"$out"
DEVKIT_ENV=(QT_QPA_PLATFORMTHEME=qt6ct)
out=$(env_of true)
check "env: an app that asks for a platform theme in DEVKIT_ENV gets it" grep -qx 'QT_QPA_PLATFORMTHEME=qt6ct' <<<"$out"
DEVKIT_ENV=()
# The app's own launcher clears it too (the app is started by the compositor, which may carry the caller's environment).
conf_app() { printf '# shellcheck shell=bash\nDEVKIT_APP_CMD=(bin/myapp)\n%s\n' "$1" >"$app/devkit.conf"; DEVKIT_APP_ROOT=$app devkit_load_config; }
printf '#!/usr/bin/env bash\necho "theme: ${QT_QPA_PLATFORMTHEME:-unset}"\n' >"$app/bin/myapp"
conf_app ''
mkdir -p "$NEST_HOME" "$NEST_BIN"; app_launcher_write
env -i PATH="$PATH" QT_QPA_PLATFORMTHEME=qtengine "$NEST_BIN/app-launch"
check "env: the app's launcher clears the caller's QT_QPA_PLATFORMTHEME" grep -qx 'theme: unset' "$NEST/app.log"
conf_app 'TOUR_APP_ENV=(QT_QPA_PLATFORMTHEME=qt6ct)'
app_launcher_write
env -i PATH="$PATH" QT_QPA_PLATFORMTHEME=qtengine "$NEST_BIN/app-launch"
check "env: ... and TOUR_APP_ENV can set one on purpose" grep -qx 'theme: qt6ct' "$NEST/app.log"
finish

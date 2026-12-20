#!/bin/bash
# App launcher entry, icon and Omarchy menu entry (Appearance -> Lock Screen) for the
# explorer. A plugin cannot run anything when it is installed, so these are
# opt-in: the Settings tab's "Omarchy menu" row and `omarchy-shell lock
# setMenuEntry on` both come through here.
#   install.sh            add them
#   install.sh --remove   take them out again
#   install.sh --status   print "installed", "outdated" or "missing"
#
# Omarchy 4.6 renamed the menu's Style section to Appearance (keeping "style"
# only as a route alias), which left the old "style.lockscreen" entry without a
# parent: it no longer showed under Appearance or in a search from there.
# --status reports such an install as "outdated", and installing again swaps the
# old line for the new one.
#
# Everything written lands under $HOME through safe-paths.sh: an owner-checked
# directory chain with no symlinks, and atomic replacement from inside the
# target directory. A symlink sitting where one of our files should be is
# refused, never followed.
set -e
here=$(cd "$(dirname "$0")" && pwd)
apps=$HOME/.local/share/applications
icons=$HOME/.local/share/icons/hicolor/scalable/apps
extensions=$HOME/.config/omarchy/extensions
menu_name=omarchy-menu.jsonc
key='"appearance.lockscreen"'
legacy_key='"style.lockscreen"'

# shellcheck source=extras/safe-paths.sh
source "$here/safe-paths.sh"

present() {
  [[ -f $apps/lock-screen-explorer.desktop && ! -L $apps/lock-screen-explorer.desktop ]] || return 1
  [[ -f $extensions/$menu_name && ! -L $extensions/$menu_name ]] || return 1
  grep -q "$key" "$extensions/$menu_name"
}

# The desktop entry is there and the menu still carries the pre-4.6 key.
outdated() {
  [[ -f $apps/lock-screen-explorer.desktop && ! -L $apps/lock-screen-explorer.desktop ]] || return 1
  [[ -f $extensions/$menu_name && ! -L $extensions/$menu_name ]] || return 1
  grep -q "$legacy_key" "$extensions/$menu_name"
}

# Drop our lines (current and legacy key) from the menu on stdin; the rest of
# the file is the user's. The last entry left before the closing brace loses
# its trailing comma.
strip_ours() {
  awk -v k="$key" -v l="$legacy_key" '
    { if (index($0, k) == 0 && index($0, l) == 0) out[++n] = $0 }
    END {
      last = n; while (last > 0 && out[last] !~ /}/) last--
      prev = last - 1
      while (prev > 0 && (out[prev] ~ /^[[:space:]]*$/ || out[prev] ~ /^[[:space:]]*\/\//)) prev--
      if (prev > 0) sub(/,[[:space:]]*$/, "", out[prev])
      for (i = 1; i <= n; i++) print out[i]
    }'
}

refresh() {
  update-desktop-database "$apps" 2>/dev/null || true
  gtk-update-icon-cache -q "$HOME/.local/share/icons/hicolor" 2>/dev/null || true
  # Omarchy 4 re-reads the JSONC on request; older releases parse it on open.
  omarchy-menu refresh >/dev/null 2>&1 || true
}

# The menu file is read only when it is a plain file of ours.
read_menu() {
  local file=$extensions/$menu_name
  [[ -e $file ]] || { printf '{\n}\n'; return 0; }
  [[ -f $file && ! -L $file && -O $file ]] || fail "refusing to edit $file: not a plain file we own"
  cat -- "$file"
}

case "${1:-}" in
  --status)
    if present; then echo installed; elif outdated; then echo outdated; else echo missing; fi
    exit 0
    ;;
  --remove)
    drop_file "$apps" lock-screen-explorer.desktop
    drop_file "$icons" lock-screen-explorer.svg
    if [[ -e $extensions/$menu_name ]] && read_menu | grep -qe "$key" -e "$legacy_key"; then
      menu=$(read_menu)
      printf '%s\n' "$menu" | strip_ours | put_file "$extensions" "$menu_name"
    fi
    refresh
    echo "removed the launcher and Omarchy menu entries"
    exit 0
    ;;
  "") ;;
  *) echo "usage: install.sh [--remove|--status]" >&2; exit 2 ;;
esac

put_file "$apps" lock-screen-explorer.desktop < "$here/lock-screen-explorer.desktop"
put_file "$icons" lock-screen-explorer.svg < "$here/lock-screen-explorer.svg"

if [[ -e $extensions/$menu_name ]] && read_menu | grep -q "$key" && ! read_menu | grep -q "$legacy_key"; then
  echo "menu entry already present"
else
  # Insert before the final closing brace, replacing a pre-4.6 entry if any.
  entry='  "appearance.lockscreen": {"icon":"󰌾","label":"Lock Screen","aliases":["lockscreen","lock-screen"],"description":"Preview and choose a lock screen design","action":"omarchy-shell lock explore"}'
  menu=$(read_menu)
  printf '%s\n' "$menu" | strip_ours | awk -v e="$entry" '
    { lines[NR]=$0 }
    END {
      last=NR; while (last>0 && lines[last] !~ /}/) last--
      prev=last-1; while (prev>0 && (lines[prev] ~ /^[[:space:]]*$/ || lines[prev] ~ /^[[:space:]]*\/\//)) prev--
      if (prev>0 && lines[prev] !~ /[{,][[:space:]]*$/) lines[prev]=lines[prev] ","
      for (i=1;i<last;i++) print lines[i]
      print e
      for (i=last;i<=NR;i++) print lines[i]
    }' | put_file "$extensions" "$menu_name"
  echo "added Appearance -> Lock Screen to the Omarchy menu"
fi

refresh
echo "done. Open it from the app launcher (Lock Screen Explorer) or the Omarchy menu under Appearance."

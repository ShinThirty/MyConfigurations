#!/usr/bin/env bash
#
# Makes keymap.darwin.xml, "macOS AeroSpace", IntelliJ IDEA's keymap on this
# Mac, and turns off the macOS shortcuts that take keys IntelliJ's macOS keymap
# uses (MIGRATION.md section 3). Which keys belong to whom, as cheatsheet.md has it:
#
#   ctrl+alt, ctrl+alt+shift  AeroSpace, in every app
#   ctrl                      vim in the editor (ideavimrc's sethandler lines),
#                             IntelliJ everywhere else
#   space as leader           IdeaVim: the editor's actions
#   cmd                       IntelliJ: its actions, in every window
#
# keymap.darwin.xml is IntelliJ's macOS keymap with cmd added to each ctrl+alt
# shortcut, which AeroSpace would otherwise take: Optimize Imports, ctrl+alt+O,
# is ctrl+alt+cmd+O. Neither IntelliJ nor macOS uses ctrl+alt+cmd. It was made
# from IntelliJ 2025.3's keymaps and bundled plugins, and 2026.1's keymaps are
# the same; a later version can bring a ctrl+alt shortcut of its own, which this
# doesn't look for.
#
# The keymap goes into each IntelliJIdea* settings folder: the local IDE's, and
# the one JetBrains Client uses for a remote workspace. It's made the active
# keymap there, in options/mac/keymap.xml, which IntelliJ writes on exit, so
# this stops while IntelliJ or JetBrains Client is running.
#
# The macOS shortcuts it turns off, with what they take from IntelliJ:
#
#   shift+cmd+A, shift+cmd+M  Terminal's Services that search for and open a man
#                             page (Find Action, Move to Another Changelist)
#   shift+cmd+L               Safari's Service Search With Google (the database
#                             tools' Open New Query File)
#   alt+cmd+D                 Turn Dock hiding on/off (the database results' Set
#                             DEFAULT)
#   shift+cmd+/               Show Help menu (Comment with Block Comment)
#   ctrl+Return               Show contextual menu (Generate)
#   ctrl+left, ctrl+right     Move to the previous or next Space, which AeroSpace's
#                             workspaces replace (previous or next tab), and
#                             their shift versions (previous or next editor tab)
#   ctrl+shift+up, +down      Mission Control and App windows in slow motion
#                             (previous or next method)
#   ctrl+space, ctrl+alt+space  Select the previous or next input source, which
#                             the Globe key replaces (MIGRATION.md section 1):
#                             Basic Completion, and nvim's completion menu
#   fn+ctrl+F, C, R, arrows,  Window tiling (Fill, Center, Return to Previous
#   fn+ctrl+shift+arrows      Size, the halves, Arrange), which AeroSpace's tiling
#                             replaces. macOS stores an arrow with fn always on,
#                             so these sit on plain ctrl+arrows and
#                             ctrl+shift+arrows (IdeaVim's and the previous ones)
#
# Mission Control (ctrl+up) and App windows (ctrl+down) stay. IntelliJ still
# lists two conflicts, each the same command on both sides: cmd+M, Minimize, and
# shift+cmd+[ and ], which IntelliJ adds itself as macOS's window tabs (previous
# or next tab). Its list shows each action's every shortcut, so ctrl+left and
# ctrl+right, the tab actions' others, appear there too.
#
# --check writes nothing; it lists what isn't as above instead, and
# mac/steps/80-settings.zsh runs it.
#
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
name='macOS AeroSpace'
jetbrains="$HOME/Library/Application Support/JetBrains"
# Bash expands a bare ~ in ${path/#$HOME/~} back to $HOME, so the paths this
# prints take their ~ from a variable
tilde='~'
check=false
[[ ${1-} == --check ]] && check=true

if ! $check && pgrep -f 'IntelliJ IDEA.app/Contents/MacOS/' >/dev/null; then
  echo 'IntelliJ or JetBrains Client is running; quit it, then run this again' >&2
  exit 1
fi

# The keymap, and the active keymap, in each settings folder
shopt -s nullglob
for dir in "$jetbrains"/IntelliJIdea*/; do
  dir=${dir%/}
  shown=${dir/#$HOME/$tilde}
  file="$dir/keymaps/$name.xml"
  if ! cmp -s "$here/keymap.darwin.xml" "$file"; then
    if $check; then
      echo "IntelliJ's keymap in $shown is missing, or not intellij/keymap.darwin.xml"
    else
      mkdir -p "$dir/keymaps"
      cp "$here/keymap.darwin.xml" "$file"
      echo "Keymap $name is in $shown"
    fi
  fi
  active="$dir/options/mac/keymap.xml"
  grep -qF "<active_keymap name=\"$name\"" "$active" 2>/dev/null && continue
  if $check; then
    echo "IntelliJ's active keymap in $shown isn't $name"
    continue
  fi
  element="<active_keymap name=\"$name\" />"
  if grep -q '<active_keymap ' "$active" 2>/dev/null; then
    sed -i '' "s|<active_keymap [^>]*>|$element|" "$active"
  elif grep -q '<component name="KeymapManager"' "$active" 2>/dev/null; then
    sed -i '' "s|<component name=\"KeymapManager\"[^>]*>|&\\
    $element|" "$active"
  elif [[ -f $active ]]; then
    sed -i '' "s|</application>|  <component name=\"KeymapManager\">\\
    $element\\
  </component>\\
&|" "$active"
  else
    mkdir -p "${active%/*}"
    cat >"$active" <<EOF
<application>
  <component name="KeymapManager">
    $element
  </component>
</application>
EOF
  fi
  echo "$name is the active keymap in $shown"
done

# macOS's shortcuts, by ID in com.apple.symbolichotkeys: the ID, what System
# Settings → Keyboard → Keyboard Shortcuts calls it, and its default key as
# macOS stores it (character, key code, modifiers), which a disabled entry keeps
hotkeys=(
  98 'Show Help menu (shift+cmd+/)' '47 44 1179648'
  159 'Show contextual menu (ctrl+Return)' '65535 36 262144'
  79 'Move to previous space (ctrl+left)' '65535 123 8650752'
  80 'Move to previous space, shift version (ctrl+shift+left)' '65535 123 8781824'
  81 'Move to next space (ctrl+right)' '65535 124 8650752'
  82 'Move to next space, shift version (ctrl+shift+right)' '65535 124 8781824'
  34 'Mission Control in slow motion (ctrl+shift+up)' '65535 126 8781824'
  35 'App windows in slow motion (ctrl+shift+down)' '65535 125 8781824'
  60 'Select the previous input source (ctrl+space)' '32 49 262144'
  61 'Select next source in Input menu (ctrl+alt+space)' '32 49 786432'
  52 'Turn Dock hiding on/off (alt+cmd+D)' '100 2 1572864'
  237 'Fill (fn+ctrl+F)' '102 3 8650752'
  238 'Center (fn+ctrl+C)' '99 8 8650752'
  239 'Return to Previous Size (fn+ctrl+R)' '114 15 8650752'
  240 'Tile Left Half (fn+ctrl+left)' '65535 123 8650752'
  241 'Tile Right Half (fn+ctrl+right)' '65535 124 8650752'
  242 'Tile Top Half (fn+ctrl+up)' '65535 126 8650752'
  243 'Tile Bottom Half (fn+ctrl+down)' '65535 125 8650752'
  248 'Arrange Left and Right (fn+ctrl+shift+left)' '65535 123 8781824'
  249 'Arrange Right and Left (fn+ctrl+shift+right)' '65535 124 8781824'
  250 'Arrange Top and Bottom (fn+ctrl+shift+up)' '65535 126 8781824'
  251 'Arrange Bottom and Top (fn+ctrl+shift+down)' '65535 125 8781824'
)
# The Services: the name in pbs's NSServicesStatus, and what it is
services=(
  'com.apple.Terminal - Search man Page Index in Terminal - searchManPages'
  "Terminal's Service Search man Page Index (shift+cmd+A)"
  'com.apple.Terminal - Open man Page in Terminal - openManPage'
  "Terminal's Service Open man Page (shift+cmd+M)"
  'com.apple.Safari - Search With %WebSearchProvider@ - searchWithWebSearchProvider'
  "Safari's Service Search With Google (shift+cmd+L)"
)

json() { defaults export "$1" - 2>/dev/null | plutil -convert json -o - - 2>/dev/null || echo '{}'; }
symbolic="$(json com.apple.symbolichotkeys)"
pbs="$(json pbs)"
changed=false

set -- "${hotkeys[@]}"
while (($#)); do
  id=$1 what=$2
  read -r char code mods <<<"$3"
  shift 3
  # An ID with no entry is on, at its default key
  jq -e --arg id "$id" '.AppleSymbolicHotKeys[$id].enabled | . == false or . == 0' \
    <<<"$symbolic" >/dev/null && continue
  if $check; then
    echo "macOS's $what is on"
    continue
  fi
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$id" \
    "<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>$char</integer><integer>$code</integer><integer>$mods</integer></array><key>type</key><string>standard</string></dict></dict>"
  echo "Turned off macOS's $what"
  changed=true
done

set -- "${services[@]}"
while (($#)); do
  service=$1 what=$2
  shift 2
  jq -e --arg s "$service" '.NSServicesStatus[$s].enabled_services_menu | . == false or . == 0' \
    <<<"$pbs" >/dev/null && continue
  if $check; then
    echo "$what is on"
    continue
  fi
  defaults write pbs NSServicesStatus -dict-add "$service" \
    '<dict><key>enabled_context_menu</key><false/><key>enabled_services_menu</key><false/><key>presentation_modes</key><dict><key>ContextMenu</key><false/><key>ServicesMenu</key><false/></dict></dict>'
  echo "Turned off $what"
  changed=true
done

if $changed; then
  # Without a logout: the window server rereads its shortcuts, pbs its Services
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  /System/Library/CoreServices/pbs -update
fi

#!/bin/bash
# Install Voice Pipes on an Apple silicon Mac. No sudo, shell profile changes or privacy resets.
# The release workflow publishes this file beside the signed app. Compatible with macOS Bash 3.2.
set -euo pipefail

REPO="https://github.com/brancusi/voice-tools-releases/releases"
TEAM="7F3RGY9LG8"
APP="Voice Pipes.app"
BUNDLE_ID="io.github.brancusi.voice-tools"
EXE="Contents/MacOS/VoiceTools"
PREF="$HOME/.config/voice-pipes"
apps_dir="" bin_dir="" version="" skill=1 launch=1 uninstall=0
work="" mount="" stage="" dest="" previous="" installed=0

usage() {
  cat <<'USAGE'
Voice Pipes for Mac · app, vp and agent skill
  curl -fsSL https://voicepipes.app/install.sh | /bin/bash
  curl -fsSL https://voicepipes.app/install.sh | /bin/bash -s -- [options]

  --apps-dir <dir>   install here (default: current location, /Applications or ~/Applications)
  --bin-dir <dir>    link vp and voicepipes here
  --version <x.y.z>  install a particular release (default: latest)
  --no-skill         skip the skill and disable automatic skill updates until vp agents install
  --no-launch        leave the app closed
  --uninstall        remove the app, its links and managed skill, keeping data, models and permissions
  -h, --help         print this help
USAGE
}

fail() {
  printf 'error: %s\n' "$1" >&2
  if [[ -n "${2:-}" ]]; then printf 'hint: %s\n' "$2" >&2; fi
  exit "${3:-1}"
}

# Use the Apple tools on this Mac even when an agent has customized its PATH.
verify_app() {
  local app="$1"
  [[ -d "$app" && ! -L "$app" && -x "$app/$EXE" && ! -L "$app/$EXE" ]] ||
    fail "Expected a Voice Pipes app at $app. Left it alone."
  /usr/bin/codesign --verify --deep --strict "$app" 2>/dev/null ||
    fail "The signature on $app does not verify. Nothing was replaced."
  /usr/bin/codesign --verify -R="anchor apple generic and identifier \"$BUNDLE_ID\" and certificate leaf[subject.OU] = \"$TEAM\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$app" 2>/dev/null ||
    fail "Expected the Voice Pipes Developer ID ($TEAM) and bundle identifier. Nothing was replaced."
}

# No Apple Events to System Events or the app. NSRunningApplication can quit just this copy.
quit_app() {
  /usr/bin/osascript -l JavaScript - "$dest/$APP" "$BUNDLE_ID" <<'JS' || fail "Voice Pipes couldn't quit." "Quit it from the menu bar and try again."
ObjC.import('AppKit')
function run(argv) {
  var apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier(argv[1])
  for (var i = 0; i < apps.count; i++) {
    var app = apps.objectAtIndex(i)
    if (ObjC.unwrap(app.bundleURL.URLByResolvingSymlinksInPath.path) !== argv[0]) continue
    app.terminate
    for (var n = 0; !app.terminated && n < 40; n++) $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.25))
    if (!app.terminated) throw Error('Application still running')
  }
}
JS
}

cleanup() {
  local result=$?
  trap - EXIT
  if [[ -n "$previous" && -d "$previous" && $installed == 0 ]]; then
    if [[ -e "$dest/$APP" ]] || ! /bin/mv "$previous" "$dest/$APP"; then
      printf 'Your previous app is safe at %s\n' "$previous" >&2
      stage=""
    fi
  fi
  if [[ -n "$stage" ]]; then /bin/rm -rf "$stage"; fi
  if [[ -n "$mount" ]]; then
    /usr/bin/hdiutil detach "$mount" -quiet >/dev/null 2>&1 || {
      printf 'Eject the Voice Pipes disk image in Finder.\n' >&2
      work=""
    }
  fi
  if [[ -n "$work" ]]; then /bin/rm -rf "$work"; fi
  exit "$result"
}

# Pinned older versions don't recognize externally managed skill folders. Do not let an old
# CLI remove user files or follow a shared link into a different checkout.
legacy_skill_conflict() {
  local dir
  for dir in "$HOME/.claude" "$HOME/.codex" "$HOME/.agents"; do
    if [[ -L "$dir" || -L "$dir/skills" || -L "$dir/skills/voice-pipes" || -e "$dir/skills/voice-pipes" ]]; then
      return 0
    fi
  done
  return 1
}

remove_installation() {
  local exe="$dest/$APP/$EXE" opted=0 link target dir
  [[ -d "$dest/$APP" ]] || fail "No Voice Pipes app in $dest." "Use --apps-dir if it's elsewhere."
  verify_app "$dest/$APP"
  quit_app
  [[ ! -e "$PREF/.agent-skill-off" ]] || opted=1
  if "$exe" --cli setup --help >/dev/null 2>&1; then
    "$exe" --cli agents uninstall || fail "Could not remove the managed skill. The app is still installed."
    if [[ $opted == 0 ]]; then /bin/rm -f "$PREF/.agent-skill-off"; fi
  else
    echo "kept: existing agent folders (older app)"
  fi
  local bins=(/usr/local/bin /opt/homebrew/bin "$HOME/.local/bin")
  if [[ -n "$bin_dir" ]]; then bins+=("$bin_dir"); fi
  if [[ -f "$PREF/.cli-directory" ]]; then bins+=("$(<"$PREF/.cli-directory")"); fi
  for dir in "${bins[@]}"; do
    [[ "$dir" == /* ]] || continue
    for link in "$dir/vp" "$dir/voicepipes"; do
      [[ -L "$link" ]] || continue
      target="$(/usr/bin/readlink "$link")"
      [[ "$target" == "$dest/$APP/$EXE" ]] || continue
      /bin/rm -f "$link" || fail "Can't remove $link. The app is still installed."
      printf 'removed: %s\n' "$link"
    done
  done
  /bin/rm -rf "${dest:?}/$APP"
  printf 'removed: %s/%s\n' "$dest" "$APP"
  echo "kept: config, history, vocabulary, Keychain, models and macOS permissions"
}

install_tools() {
  local exe="$dest/$APP/$EXE" cli vp="" current=0 link status permissions
  local install_args=(--cli install --json)
  if "$exe" --cli setup --help >/dev/null 2>&1; then
    current=1
  else
    # Older releases check links one at a time and replace dangling symlinks.
    if [[ -z "$bin_dir" ]]; then
      if [[ -w /usr/local/bin ]]; then bin_dir=/usr/local/bin; else bin_dir="$HOME/.local/bin"; fi
    fi
    for link in "$bin_dir/vp" "$bin_dir/voicepipes"; do
      if [[ -e "$link" || -L "$link" ]] && [[ "$(/usr/bin/readlink "$link" || true)" != "$exe" ]]; then
        printf 'warning: %s is in use. Left both command names alone.\n' "$link" >&2
        bin_dir=""
        break
      fi
    done
    # Even when its CLI skips installation, the old app would write through links at launch.
    if legacy_skill_conflict; then
      skill=0
      echo "kept: existing agent folders (older app). Run vp agents install after upgrading to 1.25 or later."
    fi
  fi
  if [[ -n "$bin_dir" ]]; then install_args+=(--dir "$bin_dir"); fi
  if [[ $current == 0 && -z "$bin_dir" ]]; then
    vp=""
  elif cli="$("$exe" "${install_args[@]}")"; then
    vp="$(printf %s "$cli" | /usr/bin/plutil -extract linked.0 raw -o - -)"
    vp="${vp/#\~/$HOME}"
    printf 'vp: %s\n' "$vp"
  else
    printf 'warning: %s\n' "$cli" >&2
  fi
  if [[ $skill == 0 ]]; then
    /bin/mkdir -p "$PREF"
    if [[ ! -e "$PREF/.agent-skill-off" ]]; then
      (set -C; echo "Run vp agents install to enable skill updates." > "$PREF/.agent-skill-off")
    fi
  elif [[ ! -e "$PREF/.agent-skill-off" ]]; then
    "$exe" --cli agents install --json || printf 'warning: check vp agents status\n' >&2
  fi
  if [[ -e "$PREF/.agent-skill-off" ]]; then echo "skill: automatic updates off"; fi

  if [[ $launch == 1 ]]; then
    if [[ $current == 1 ]]; then
      "$exe" --cli setup --json || fail "The app was installed but setup did not respond." "Open $dest/$APP, then run vp setup."
    else
      /usr/bin/open -g "$dest/$APP"
      "$exe" --cli ui --json >/dev/null
      status="$("$exe" --cli status --json)"
      permissions="$(printf %s "$status" | /usr/bin/plutil -extract permissions raw -o - -)"
      if [[ "$permissions" == *"not allowed"* ]]; then
        "$exe" --cli open onboarding --step permissions --json >/dev/null
      fi
      printf 'permissions: %s\n' "$permissions"
    fi
  fi
  if [[ -n "$vp" && -x "$vp" ]]; then
    printf 'check: %q ' "$vp"
  else
    printf 'check: %q --cli ' "$exe"
  fi
  if [[ $current == 1 && $launch == 1 ]]; then echo "setup --check --json"; else echo "status --json"; fi
}

main() {
  local url src dir new_version
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --apps-dir|--bin-dir|--version)
        [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || fail "$1 needs a value." "See --help." 2
        case "$1" in
          --apps-dir) apps_dir="${2/#\~/$HOME}" ;;
          --bin-dir) bin_dir="${2/#\~/$HOME}" ;;
          --version) version="${2#v}"; [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Use --version x.y.z." "" 2 ;;
        esac
        shift 2 ;;
      --no-skill) skill=0; shift ;;
      --no-launch) launch=0; shift ;;
      --uninstall) uninstall=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) fail "Unknown option $1" "See --help." 2 ;;
    esac
  done
  [[ "$(uname -s)" == Darwin ]] || fail "Voice Pipes is a Mac app."
  [[ "$(uname -m)" == arm64 || "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]] ||
    fail "Voice Pipes needs an Apple silicon Mac (M1 or later)."
  [[ "$(/usr/bin/sw_vers -productVersion | cut -d. -f1)" -ge 14 ]] || fail "Voice Pipes needs macOS 14 or later."
  if [[ -n "$bin_dir" && "$bin_dir" != /* ]]; then bin_dir="$PWD/$bin_dir"; fi
  dest="$apps_dir"
  if [[ -z "$dest" ]]; then
    for dir in /Applications "$HOME/Applications"; do
      if [[ -e "$dir/$APP" || -L "$dir/$APP" ]]; then dest="$dir"; break; fi
    done
  fi
  if [[ -z "$dest" ]]; then
    if [[ -w /Applications ]]; then dest=/Applications; else dest="$HOME/Applications"; fi
  fi
  if [[ $uninstall == 0 ]]; then /bin/mkdir -p "$dest"; fi
  dest="$(cd "$dest" && pwd -P)" || fail "Cannot access the Applications folder."
  [[ -w "$dest" ]] || fail "Cannot write to $dest." "Use --apps-dir ~/Applications."
  if [[ $uninstall == 1 ]]; then remove_installation; return; fi
  if [[ -e "$dest/$APP" || -L "$dest/$APP" ]]; then verify_app "$dest/$APP"; fi

  work="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/voicepipes.XXXXXX")"
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM
  url="$REPO/latest/download/Voice-Pipes.dmg"
  if [[ -n "$version" ]]; then url="$REPO/download/v$version/Voice-Pipes-$version.dmg"; fi
  echo "downloading: $url"
  /usr/bin/curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --connect-timeout 20 -o "$work/app.dmg" "$url" ||
    fail "Download failed." "Check your connection and $REPO."
  /bin/mkdir "$work/mnt"
  /usr/bin/hdiutil attach "$work/app.dmg" -nobrowse -readonly -noautoopen -mountpoint "$work/mnt" -quiet ||
    fail "Could not open the disk image."
  mount="$work/mnt"
  src="$mount/$APP"
  verify_app "$src"
  /usr/sbin/spctl --assess --type execute "$src" 2>/dev/null || fail "Gatekeeper rejected Voice Pipes. Nothing was replaced."
  new_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$src/Contents/Info.plist")"
  [[ -z "$version" || "$version" == "$new_version" ]] || fail "Expected $version, received $new_version."
  # Repair tool links and resume setup in place on a repeat install of the same verified build.
  if [[ $launch == 1 && -d "$dest/$APP" ]] && /usr/bin/cmp -s "$src/$EXE" "$dest/$APP/$EXE"; then
    printf 'already installed: %s/%s (%s)\n' "$dest" "$APP" "$new_version"
    install_tools
    return
  fi
  stage="$(/usr/bin/mktemp -d "$dest/.voice-pipes.XXXXXX")"
  /usr/bin/ditto "$src" "$stage/$APP"
  verify_app "$stage/$APP"
  if [[ -e "$dest/$APP" ]]; then
    quit_app
    previous="$stage/previous.app"
    /bin/mv "$dest/$APP" "$previous"
  fi
  /bin/mv "$stage/$APP" "$dest/$APP"
  installed=1
  printf 'installed: %s/%s (%s)\n' "$dest" "$APP" "$new_version"
  install_tools
}

# A truncated download must never begin installing the app.
main "$@"

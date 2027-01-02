#!/bin/bash
set -euo pipefail

label=com.cosmaxis.boringnotch.usage-reader
domain="gui/$(id -u)"
job="$domain/$label"
plist="$HOME/Library/LaunchAgents/$label.plist"
support="$HOME/Library/Application Support/Boring Notch AI Usage"
reader="$support/boringnotch-usage"

usage() {
    printf 'Usage: bash %s install [--devin-credentials /absolute/path/to/credentials.toml] | uninstall\n' "$0" >&2
    exit 2
}

unload() {
    if /bin/launchctl print "$job" >/dev/null 2>&1; then
        /bin/launchctl bootout "$job"
    fi
}

case "${1-}" in
    install) shift ;;
    uninstall)
        [[ $# == 1 ]] || usage
        unload
        rm -f "$plist" "$reader"
        exit 0 ;;
    *) usage ;;
esac
if (( $# )) && [[ $# != 2 || $1 != --devin-credentials || $2 != /* ]]; then
    usage
fi

package=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
swift build --package-path "$package" --product boringnotch-usage
bin=$(swift build --package-path "$package" --show-bin-path)

umask 077
mkdir -p "$support" "${plist%/*}"
tmp=$(mktemp -d "$support/.reader-install.XXXXXXXX")
trap 'rm -f "$tmp/agent.plist" "$tmp/reader"; rmdir "$tmp"' EXIT
install -m 700 "$bin/boringnotch-usage" "$tmp/reader"

config="$tmp/agent.plist"
/usr/bin/plutil -create xml1 "$config"
/usr/bin/plutil -insert Label -string "$label" "$config"
/usr/bin/plutil -insert KeepAlive -bool YES "$config"
/usr/bin/plutil -insert ProgramArguments -array "$config"
/usr/bin/plutil -insert ProgramArguments.0 -string "$reader" "$config"
if (( $# )); then
    /usr/bin/plutil -insert ProgramArguments.1 -string "$1" "$config"
    /usr/bin/plutil -insert ProgramArguments.2 -string "$2" "$config"
fi
/usr/bin/plutil -insert EnvironmentVariables -dictionary "$config"
/usr/bin/plutil -insert EnvironmentVariables.PATH -string "$PATH" "$config"
if [[ -n ${CODEX_HOME:-} ]]; then
    /usr/bin/plutil -insert EnvironmentVariables.CODEX_HOME -string "$CODEX_HOME" "$config"
fi

unload
if /usr/sbin/lsof -t -- "$support/reader.lock" >/dev/null 2>&1; then
    printf 'Stop the running AI Usage reader before installing the login item.\n' >&2
    exit 1
fi
mv -f "$tmp/reader" "$reader"
mv -f "$config" "$plist"
/bin/launchctl bootstrap "$domain" "$plist"
printf 'AI Usage reader installed. Pair this folder in AI Usage Settings:\n%s/Exchange\n' "$support"

#!/usr/bin/env bash
# Create a GPG encrypted recovery archive without a plaintext tar on disk.
set -Eeuo pipefail
umask 077

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
out="$repo/profiles.tar.gpg"
profiles=()
extras=()
usage() {
    printf 'Usage: %s [--profile NAME]... [--extra /absolute/path]...\n' "$0"
    printf 'Default profiles: SHT22 VS11.65.6 ws-bkk. Extra files must be individually reviewed.\n'
}
while (($#)); do
    case $1 in
        --profile) (($# >= 2)) || { usage; exit 2; }; profiles+=("$2"); shift 2;;
        --extra) (($# >= 2)) || { usage; exit 2; }; extras+=("$2"); shift 2;;
        -h|--help) usage; exit 0;;
        *) usage; exit 2;;
    esac
done
(("${#profiles[@]}")) || profiles=(SHT22 VS11.65.6 ws-bkk)
for cmd in nmcli sudo find grep tar gpg mktemp realpath; do
    command -v "$cmd" >/dev/null || { printf 'Missing command: %s\n' "$cmd" >&2; exit 1; }
done
[[ -t 0 && -t 1 ]] || { printf 'Run locally in an interactive terminal for sudo and the GPG passphrase.\n' >&2; exit 1; }
export GPG_TTY=$(tty)
sudo -v
declare -a files=()
for profile in "${profiles[@]}"; do
    uuid=$(nmcli -g connection.uuid connection show id "$profile") || {
        printf 'Profile absent: %s. Select existing profiles with --profile.\n' "$profile" >&2; exit 1;
    }
    [[ $uuid =~ ^[[:xdigit:]-]+$ && $uuid != *$'\n'* ]] || { printf 'Ambiguous profile: %s\n' "$profile" >&2; exit 1; }
    matches=$(sudo find /etc/NetworkManager/system-connections -maxdepth 1 -type f -exec grep -lFx "uuid=$uuid" {} +)
    [[ -n $matches && $matches != *$'\n'* ]] || {
        printf 'Could not locate a unique persistent profile for %s. Review profile storage manually.\n' "$profile" >&2; exit 1;
    }
    files+=("${matches#/}")
done
for extra in "${extras[@]}"; do
    [[ $extra == /* ]] || { printf 'Extra path must be absolute: %s\n' "$extra" >&2; exit 1; }
    resolved=$(sudo realpath -e -- "$extra")
    sudo test -f "$resolved" || { printf 'Extra must be a regular file: %s\n' "$extra" >&2; exit 1; }
    files+=("${resolved#/}")
done
printf 'Encrypting %s selected file(s). No plaintext archive will be written.\n' "${#files[@]}"
tmp=$(mktemp -- "$repo/.profiles.tar.gpg.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
sudo tar -C / -cf - -- "${files[@]}" | gpg --yes --symmetric --cipher-algo AES256 --output "$tmp"
[[ -s $tmp ]] || { printf 'Encrypted archive is empty.\n' >&2; exit 1; }
chmod 600 "$tmp"
mv -f -- "$tmp" "$out"
trap - EXIT
printf 'Encrypted archive created: %s\n' "$out"
printf 'Keep the passphrase offline; verify with: gpg --decrypt profiles.tar.gpg | tar -tf -\n'

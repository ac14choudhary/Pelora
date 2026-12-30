#!/bin/bash
# Select the developer team locally. No certificate, key or team ID enters Git.
set -euo pipefail
cd "$(dirname "$0")/.."
config=App/Signing.local.xcconfig
if [[ -f "$config" ]]; then
    echo "Using existing $config. Edit it directly to change teams."
    exit 0
fi
team=""
if [[ $# -gt 0 ]]; then team="$1"; fi
if [[ -z "$team" ]]; then
    count=$(security find-identity -v -p codesigning | awk '/"Apple Development:/{n++} END{print n+0}')
    if [[ "$count" != 1 ]]; then
        echo "Expected one Apple Development identity. Install one in Xcode or specify the team ID as an argument." >&2
        exit 1
    fi
    team=$(security find-certificate -c "Apple Development:" -p |
        openssl x509 -noout -subject -nameopt sep_multiline | awk -F= '/OU=/{print $2;exit}')
fi
if ! [[ "$team" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "A 10-character Apple Developer team ID is required." >&2
    exit 1
fi
printf 'CODE_SIGN_IDENTITY = Apple Development\nDEVELOPMENT_TEAM = %s\n' "$team" > "$config"
echo "Configured local Apple Development signing for Debug and Release."

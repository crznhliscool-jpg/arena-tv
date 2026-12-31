#!/usr/bin/env bash
# Signs release/unsigned.apk with the Arena key and writes out/ArenaTV.apk and out/update.json.
# Stops if the file, the version or the key is not exactly what release/release.json and the current app expect.
set -euo pipefail
CERT="${EXPECTED_CERT:-ebca2f3561b3aed6e3b8b137601e34790cf4fb69e50db774cc4c30f8112501b0}"
TOOLS="${TOOLS:-$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)}"
: "${ARENA_KEYSTORE_B64:?The ARENA_KEYSTORE_B64 secret is missing}" "${ARENA_KEYSTORE_PASSWORD:?The ARENA_KEYSTORE_PASSWORD secret is missing}"
J=release/release.json; version=$(jq -er .version $J); code=$(jq -er .code $J)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $code =~ ^[0-9]+$ ]] || { echo "Bad version in $J"; exit 1; }
echo "$(jq -er .sha256 $J)  release/unsigned.apk" | sha256sum -c -
"$TOOLS/aapt2" dump badging release/unsigned.apk | grep -q "^package: name='app.arena.shield' versionCode='$code' versionName='$version'" || { echo "The app inside is not version $version ($code)"; exit 1; }
work=$(mktemp -d); trap 'rm -rf -- "$work"' EXIT
printf '%s' "$ARENA_KEYSTORE_B64" | base64 -di > "$work/key.jks"
mkdir -p out
"$TOOLS/apksigner" sign --ks "$work/key.jks" --ks-type PKCS12 --ks-key-alias arena --ks-pass env:ARENA_KEYSTORE_PASSWORD --v4-signing-enabled false --out out/ArenaTV.apk release/unsigned.apk
"$TOOLS/apksigner" verify --print-certs out/ArenaTV.apk > "$work/cert.txt"
grep -qi "certificate SHA-256 digest: $CERT" "$work/cert.txt" || { echo "Signed with the wrong key"; exit 1; }
jq '{version, notes, apk: {pkg: "app.arena.shield", code, file: "ArenaTV.apk"}}' $J > out/update.json
echo "Signed Arena TV $version ($code)"

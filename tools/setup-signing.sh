#!/bin/bash
# Creates a stable self-signed code-signing identity for Slate.
#
# Why: build.sh otherwise ad-hoc signs, and an ad-hoc signature changes on every
# build. macOS ties Keychain access to the signature, so every rebuild makes
# Slate look like a new app and macOS re-asks before it can read your
# OpenProject token. A stable identity keeps the signature the same across
# builds, so you approve once.
#
# This adds a certificate to your *login* keychain and trusts it for code
# signing. It touches nothing outside your user account, and needs no sudo —
# macOS will ask you to confirm. Undo with:
#   security delete-certificate -c "Slate Local Signing" ~/Library/Keychains/login.keychain-db
set -e

NAME="Slate Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -q "$NAME"; then
    echo "▸ '$NAME' already exists — build.sh will use it."
    exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.conf" <<CONF
[ req ]
distinguished_name = dn
x509_extensions    = v3
prompt             = no
[ dn ]
CN = $NAME
[ v3 ]
basicConstraints     = critical,CA:false
keyUsage             = critical,digitalSignature
extendedKeyUsage     = critical,codeSigning
CONF

echo "▸ Generating certificate…"
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/cert.conf" 2>/dev/null
openssl pkcs12 -export -out "$WORK/slate.p12" \
    -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -passout pass: -name "$NAME" 2>/dev/null

echo "▸ Importing into your login keychain (macOS may ask you to confirm)…"
security import "$WORK/slate.p12" -k "$KEYCHAIN" -P "" -T /usr/bin/codesign -A

echo "▸ Trusting it for code signing…"
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$WORK/cert.pem"

echo "▸ Done. Re-run ./build.sh — it will pick '$NAME' up automatically."
echo "  You'll be asked for Keychain access once more, then never again."

#!/usr/bin/env bash
# Creates a stable self-signed code-signing identity for Logseq Reminders.
# This does NOT require an Apple Developer account. It only needs your login
# keychain password to trust the certificate locally.
set -euo pipefail

CERT_NAME="logseq-reminders-native"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -q "\"$CERT_NAME\""; then
  echo "Certificate '$CERT_NAME' already exists and is trusted for code signing."
  security find-identity -v -p codesigning "$KEYCHAIN" | grep "$CERT_NAME"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Creating self-signed code-signing certificate '$CERT_NAME' (10-year validity)..."

cat > "$TMP/codesign.cnf" <<EOF
[req]
default_bits       = 2048
default_md         = sha256
distinguished_name = dn
x509_extensions    = v3_codesign
prompt             = no

[dn]
CN = $CERT_NAME

[v3_codesign]
subjectKeyIdentifier   = hash
basicConstraints       = critical,CA:FALSE
extendedKeyUsage       = codeSigning
keyUsage               = critical,digitalSignature
EOF

openssl req -newkey rsa:2048 -nodes \
  -keyout "$TMP/key.pem" \
  -x509 -days 3650 \
  -out "$TMP/cert.pem" \
  -config "$TMP/codesign.cnf" 2>/dev/null

TMPPASS="$(openssl rand -hex 16)"
# -legacy is required for macOS `security import` to verify the PKCS#12 MAC
# with the OpenSSL 3 defaults used by current macOS.
openssl pkcs12 -export -legacy \
  -out "$TMP/cert.p12" \
  -inkey "$TMP/key.pem" \
  -in "$TMP/cert.pem" \
  -passout "pass:$TMPPASS" 2>/dev/null

echo "Importing into login keychain..."
security import "$TMP/cert.p12" \
  -k "$KEYCHAIN" \
  -P "$TMPPASS" \
  -T /usr/bin/codesign \
  -T /usr/bin/security

echo "Setting code-signing trust (you may be prompted for your login password)..."
security add-trusted-cert \
  -r trustRoot \
  -k "$KEYCHAIN" \
  "$TMP/cert.pem"

echo ""
echo "Done. Verifying..."
security find-identity -v -p codesigning "$KEYCHAIN" | grep "$CERT_NAME" \
  || { echo "ERROR: certificate not found in code-signing identities."; exit 1; }

echo ""
echo "SUCCESS. Certificate '$CERT_NAME' is ready."
echo "Back up your login keychain or export this certificate: losing it means"
echo "re-creating the identity and granting notification permission again."

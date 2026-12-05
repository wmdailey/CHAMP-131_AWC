#!/bin/bash
# Cloudera Cloud Factory Self-Signed Certificate Bundle Creation Guide
# Generated: 2026-12-04

set -e

#######################################
# CONFIGURATION VARIABLES
#######################################
DOMAIN="a19881.test.cldr.work"
SUBDOMAIN="student01"
COUNTRY="US"
STATE="California"
LOCATION="San Francisco"
ORGANIZATION="Cloudera"
ORG_UNIT="Edu"
COMMON_NAME="*.${DOMAIN}"

# Derived values
WILDCARD_DOMAIN="*.${DOMAIN}"
WILDCARD_SUBDOMAIN="*.${SUBDOMAIN}.${DOMAIN}"
CONSOLE_DOMAIN="console.${SUBDOMAIN}.${DOMAIN}"

echo "=================================="
echo "CCF Certificate Creation Script"
echo "=================================="
echo ""
echo "Configuration:"
echo "  Domain:        ${DOMAIN}"
echo "  Subdomain:     ${SUBDOMAIN}"
echo "  Country:       ${COUNTRY}"
echo "  State:         ${STATE}"
echo "  Location:      ${LOCATION}"
echo "  Organization:  ${ORGANIZATION}"
echo "  Org Unit:      ${ORG_UNIT}"
echo "  Common Name:   ${COMMON_NAME}"
echo "=================================="

# Step 1: Create directory for certificates
echo ""
echo "Step 1: Creating certificate directory..."
mkdir -p /tmp/ccf-certs
cd /tmp/ccf-certs

# Step 2: Generate Root CA private key
echo ""
echo "Step 2: Generating Root CA private key..."
openssl genrsa -out rootCA.key 4096

# Step 3: Generate Root CA certificate (valid for 10 years)
echo ""
echo "Step 3: Generating Root CA certificate..."
openssl req -x509 -new -nodes -key rootCA.key -sha256 -days 3650 \
  -out rootCA.crt \
  -subj "/C=${COUNTRY}/ST=${STATE}/L=${LOCATION}/O=${ORGANIZATION}/OU=${ORG_UNIT}/CN=CCF Root CA"

# Step 4: Generate server private key
echo ""
echo "Step 4: Generating server private key..."
openssl genrsa -out server.key 2048

# Step 5: Create certificate signing request (CSR)
echo ""
echo "Step 5: Creating certificate signing request..."
openssl req -new -key server.key -out server.csr \
  -subj "/C=${COUNTRY}/ST=${STATE}/L=${LOCATION}/O=${ORGANIZATION}/OU=${ORG_UNIT}/CN=${COMMON_NAME}"

# Step 6: Create SAN configuration file
echo ""
echo "Step 6: Creating SAN configuration..."
cat > san.cnf <<EOF
[req]
distinguished_name = req_distinguished_name
req_extensions = v3_req
prompt = no

[req_distinguished_name]
C = ${COUNTRY}
ST = ${STATE}
L = ${LOCATION}
O = ${ORGANIZATION}
OU = ${ORG_UNIT}
CN = ${COMMON_NAME}

[v3_req]
keyUsage = keyEncipherment, dataEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = ${WILDCARD_DOMAIN}
DNS.2 = ${WILDCARD_SUBDOMAIN}
DNS.3 = ${CONSOLE_DOMAIN}
DNS.4 = ${DOMAIN}
EOF

# Step 7: Sign server certificate with Root CA (valid for 2 years)
echo ""
echo "Step 7: Signing server certificate with Root CA..."
openssl x509 -req -in server.csr \
  -CA rootCA.crt -CAkey rootCA.key -CAcreateserial \
  -out server.crt -days 730 -sha256 \
  -extfile san.cnf -extensions v3_req

# Step 8: Create certificate bundles
echo ""
echo "Step 8: Creating certificate bundles..."

# Full chain certificate (server cert + root CA)
cat server.crt rootCA.crt > fullchain.crt

# Bundle with private key
cat server.crt server.key > server-bundle.pem

# Complete bundle (cert + key + CA)
cat server.crt server.key rootCA.crt > complete-bundle.pem

# Step 9: Verify certificates
echo ""
echo "Step 9: Verifying certificates..."
echo ""
echo "--- Certificate Subject ---"
openssl x509 -in server.crt -text -noout | grep -A 1 "Subject:"

echo ""
echo "--- Subject Alternative Names ---"
openssl x509 -in server.crt -text -noout | grep -A 10 "Subject Alternative Name"

echo ""
echo "--- Certificate Chain Verification ---"
openssl verify -CAfile rootCA.crt server.crt

echo ""
echo "--- Certificate Validity Dates ---"
openssl x509 -in server.crt -noout -dates

# Summary
echo ""
echo "=================================="
echo "✅ Certificate Creation Complete!"
echo "=================================="
echo ""
echo "Files created in /tmp/ccf-certs/:"
ls -lh /tmp/ccf-certs/
echo ""
echo "Files you'll need for CCF Certificate Profile:"
echo "  1. Server Certificate:  server.crt or fullchain.crt"
echo "  2. Private Key:         server.key"
echo "  3. CA Certificate:      rootCA.crt"
echo ""
echo "Domain coverage:"
echo "  - ${WILDCARD_DOMAIN}"
echo "  - ${WILDCARD_SUBDOMAIN}"
echo "  - ${CONSOLE_DOMAIN}"
echo "  - ${DOMAIN}"
echo ""
echo "To view certificate contents:"
echo "  cat ~/ccf-certs/server.crt"
echo "  cat ~/ccf-certs/server.key"
echo "  cat ~/ccf-certs/rootCA.crt"
echo ""
echo "⚠️  IMPORTANT SECURITY NOTES:"
echo "  - Keep rootCA.key secure (anyone with this can create trusted certs)"
echo "  - Self-signed certificates are for LAB/TRAINING ONLY"
echo "  - Clients need to trust rootCA.crt to avoid browser warnings"
echo ""

# Create README
cat > /tmp/ccf-certs/README.txt <<EOF
CCF Self-Signed Certificate Bundle
===================================

Configuration Used:
-------------------
Domain:        ${DOMAIN}
Subdomain:     ${SUBDOMAIN}
Country:       ${COUNTRY}
State:         ${STATE}
Location:      ${LOCATION}
Organization:  ${ORGANIZATION}
Org Unit:      ${ORG_UNIT}
Common Name:   ${COMMON_NAME}

Files:
------
rootCA.key          Root CA private key (KEEP SECURE!)
rootCA.crt          Root CA certificate (trust anchor)
server.key          Server private key (for CCF profile)
server.crt          Server certificate (for CCF profile)
server.csr          Certificate signing request (reference)
fullchain.crt       Complete chain (server + root CA)
complete-bundle.pem Complete bundle (cert + key + CA)
san.cnf             SAN configuration (reference)

Domain Coverage:
----------------
${WILDCARD_DOMAIN}
${WILDCARD_SUBDOMAIN}
${CONSOLE_DOMAIN}
${DOMAIN}

Upload to CCF/Taikun Certificate Profile:
------------------------------------------
1. Go to Taikun UI → Certificate Profiles
2. Create or edit certificateProfileId "172"
3. Upload:
   - Certificate: server.crt or fullchain.crt
   - Private Key: server.key
   - CA Certificate: rootCA.crt
4. Set domain: ${WILDCARD_DOMAIN}

Verification Commands:
----------------------
# View certificate details
openssl x509 -in server.crt -text -noout

# Verify certificate chain
openssl verify -CAfile rootCA.crt server.crt

# Check SAN entries
openssl x509 -in server.crt -text -noout | grep -A 10 "Subject Alternative Name"

# Test with a service (after deploying)
openssl s_client -connect ${CONSOLE_DOMAIN}:443 -CAfile rootCA.crt

Security Notes:
---------------
⚠️  For LAB/TRAINING use only - DO NOT use in production
⚠️  rootCA.key can create ANY trusted certificate - keep it secure
⚠️  Clients need rootCA.crt in their trust store to avoid warnings
⚠️  Valid for 2 years from creation date

EOF

echo "📄 README created at /tmp/ccf-certs/README.txt"
echo ""

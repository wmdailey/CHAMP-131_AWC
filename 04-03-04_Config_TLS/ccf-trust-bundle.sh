#!/bin/bash
# ccf-trust-bundle.sh - Create self-signed CA and server certificates

set -e

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Create self-signed CA and server certificates

Files are located in: /tmp/ccf-trust-bundle

Options:
  -d, --domain DOMAIN    Domain name (default: example.com)
  -o, --output DIR       Output directory (default: /tmp/ccf-trust-bundle)
  -h, --help            Show this help

Output files:
  ca.key           Root CA private key
  ca.crt           Root CA certificate
  server.key       Server private key
  server.crt       Server certificate (signed by CA)
  ca-bundle.pem    CA bundle for trust
EOF
    exit 0
}

DOMAIN="example.com"
OUTPUT_DIR="/tmp/ccf-trust-bundle"

while [[ $# -gt 0 ]]; do
    case $1 in
        -d|--domain) DOMAIN="$2"; shift 2 ;;
        -o|--output) OUTPUT_DIR="$2"; shift 2 ;;
        -h|--help) usage ;;
        *) echo "Error: Unknown option $1"; usage ;;
    esac
done

mkdir -p "$OUTPUT_DIR"
cd "$OUTPUT_DIR"

# Generate Root CA
openssl genrsa -out ca.key 4096 2>/dev/null
openssl req -x509 -new -nodes -key ca.key -sha256 -days 3650 \
    -out ca.crt -subj "/CN=Root CA" 2>/dev/null

# Generate Server Key
openssl genrsa -out server.key 2048 2>/dev/null

# Generate Server CSR
openssl req -new -key server.key -out server.csr \
    -subj "/CN=$DOMAIN" 2>/dev/null

# Create SAN config
cat > san.cnf <<EOF
[req]
distinguished_name = req_distinguished_name
req_extensions = v3_req
[req_distinguished_name]
[v3_req]
subjectAltName = @alt_names
[alt_names]
DNS.1 = $DOMAIN
DNS.2 = *.$DOMAIN
EOF

# Sign Server Certificate
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key \
    -CAcreateserial -out server.crt -days 730 -sha256 \
    -extfile san.cnf -extensions v3_req 2>/dev/null

# Create CA Bundle
cp ca.crt ca-bundle.pem

# Cleanup
rm -f server.csr san.cnf ca.srl

echo "Certificates created in: $OUTPUT_DIR"

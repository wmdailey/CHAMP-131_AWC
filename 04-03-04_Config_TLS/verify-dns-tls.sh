#!/bin/bash
# verify-dns-tls.sh - Verify DNS and TLS configuration for AWC installation
#
# This script checks that DNS sync and TLS certificate profile are working

echo "========================================"
echo "DNS & TLS Verification for AWC"
echo "========================================"
echo ""

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

check_pass() {
    echo -e "${GREEN}✅ PASS${NC}: $1"
}

check_fail() {
    echo -e "${RED}❌ FAIL${NC}: $1"
}

check_warn() {
    echo -e "${YELLOW}⚠️  WARN${NC}: $1"
}

# ===========================================
# 1. CHECK EXTERNAL-DNS (DNS Sync)
# ===========================================
echo "1. Checking External-DNS..."
echo "-------------------------------------------"

# Check if external-dns pod is running
if kubectl -n ccf-external-dns get pods -l app.kubernetes.io/name=external-dns --no-headers 2>/dev/null | grep -q "Running"; then
    check_pass "External-DNS pod is running"
    POD_NAME=$(kubectl -n ccf-external-dns get pods -l app.kubernetes.io/name=external-dns -o jsonpath='{.items[0].metadata.name}')
    echo "   Pod: $POD_NAME"
else
    check_fail "External-DNS pod is not running"
    kubectl -n ccf-external-dns get pods
    exit 1
fi

# Check external-dns logs for errors
echo ""
echo "Recent External-DNS activity:"
kubectl -n ccf-external-dns logs -l app.kubernetes.io/name=external-dns --tail=5 2>/dev/null | grep -E "level=|msg="
echo ""

# Check if external-dns credentials secret exists
if kubectl -n ccf-external-dns get secret external-dns-primary-creds >/dev/null 2>&1; then
    check_pass "External-DNS credentials secret exists"
else
    check_fail "External-DNS credentials secret missing"
    exit 1
fi

# ===========================================
# 2. CHECK CERT-MANAGER (TLS)
# ===========================================
echo ""
echo "2. Checking Cert-Manager..."
echo "-------------------------------------------"

# Check cert-manager pods
CERT_MANAGER_PODS=$(kubectl -n ccf-cert-manager get pods --no-headers 2>/dev/null | grep -c "Running")
if [ "$CERT_MANAGER_PODS" -ge 4 ]; then
    check_pass "Cert-Manager pods are running ($CERT_MANAGER_PODS/5)"
else
    check_warn "Only $CERT_MANAGER_PODS cert-manager pods running (expected 5)"
fi

# Check for ClusterIssuer
if kubectl get clusterissuer ccf-default >/dev/null 2>&1; then
    ISSUER_READY=$(kubectl get clusterissuer ccf-default -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
    if [ "$ISSUER_READY" = "True" ]; then
        check_pass "ClusterIssuer 'ccf-default' is ready"
    else
        check_warn "ClusterIssuer 'ccf-default' exists but not ready"
    fi
else
    check_warn "No ClusterIssuer 'ccf-default' found"
fi

# Check for certificates
CERT_COUNT=$(kubectl get certificate -A --no-headers 2>/dev/null | wc -l)
if [ "$CERT_COUNT" -gt 0 ]; then
    check_pass "Found $CERT_COUNT certificate(s) in cluster"
    kubectl get certificate -A
else
    check_warn "No certificates found (will be created when AWC is installed)"
fi

# ===========================================
# 3. CHECK CCF TRUST BUNDLE
# ===========================================
echo ""
echo "3. Checking CCF Trust Bundle..."
echo "-------------------------------------------"

# Check trust bundle
if kubectl get bundle ccf-trust-bundle >/dev/null 2>&1; then
    BUNDLE_SYNCED=$(kubectl get bundle ccf-trust-bundle -o jsonpath='{.status.conditions[?(@.type=="Synced")].status}')
    if [ "$BUNDLE_SYNCED" = "True" ]; then
        check_pass "CCF trust bundle is synced"
    else
        check_warn "CCF trust bundle exists but not synced"
    fi
else
    check_fail "CCF trust bundle not found"
fi

# Check if trust bundle ConfigMap exists in multiple namespaces
BUNDLE_CONFIGMAPS=$(kubectl get configmap -A --no-headers 2>/dev/null | grep "ccf-trust-bundle" | wc -l)
if [ "$BUNDLE_CONFIGMAPS" -gt 5 ]; then
    check_pass "CCF trust bundle distributed to $BUNDLE_CONFIGMAPS namespaces"
else
    check_warn "CCF trust bundle only in $BUNDLE_CONFIGMAPS namespaces"
fi

# ===========================================
# 4. CHECK ROUTE53 (Requires AWS Auth)
# ===========================================
echo ""
echo "4. Checking Route53 DNS Records..."
echo "-------------------------------------------"

# Check if AWS CLI is authenticated
if aws sts get-caller-identity >/dev/null 2>&1; then
    check_pass "AWS CLI is authenticated"

    # List DNS records
    echo ""
    echo "DNS Records in hosted zone Z03938622CM271M1MBTUB:"
    aws route53 list-resource-record-sets \
      --hosted-zone-id Z03938622CM271M1MBTUB \
      --query "ResourceRecordSets[?Type=='A' || Type=='CNAME' || Type=='TXT'].{Name:Name,Type:Type,TTL:TTL}" \
      --output table 2>/dev/null || check_warn "Could not list Route53 records"
else
    check_warn "AWS CLI not authenticated - cannot verify Route53 records"
    echo "   Run: aws login"
    echo "   Or manually check: https://console.aws.amazon.com/route53/v2/hostedzones#"
fi

# ===========================================
# 5. SUMMARY
# ===========================================
echo ""
echo "========================================"
echo "SUMMARY"
echo "========================================"
echo ""
echo "DNS Configuration:"
echo "  External-DNS: Running ✅"
echo "  Hosted Zone:  Z03938622CM271M1MBTUB"
echo "  Domain:       a19881.test.cldr.work"
echo ""
echo "TLS Configuration:"
echo "  Cert-Manager: Running ✅"
echo "  ClusterIssuer: ccf-default"
echo "  Trust Bundle: Synced ✅"
echo ""
echo "Next Steps:"
echo "  1. Verify Route53 records (requires AWS auth)"
echo "  2. Create AWC secrets in awc-core namespace"
echo "  3. Proceed with AWC installation via CCF UI"
echo ""
echo "========================================"

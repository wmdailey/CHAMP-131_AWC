#!/bin/bash
# delete-ccf-console.sh - Delete AWC Console from CCF via API
#
# This script uses the CCF/Taikun API to delete a failed AWC console installation
# from the CCF tracking system.

set -e

# CCF API Credentials (from Kubernetes secrets)
CCF_API_HOST="api.ccf-preprod.internal.cloudera.com"
CCF_PROJECT_ID="31934"
CCF_ACCESS_KEY="ccf_KvW0ZW-sLTnOjGonrCOT"
CCF_SECRET_KEY="wrH7Dr7aZtAOTmd33tVaYqVrBote+qfXCjnpBtXnynM="

# Console name to delete
CONSOLE_NAME="${1:-student33-awc-console}"

echo "=================================="
echo "CCF Console Deletion Script"
echo "=================================="
echo ""
echo "API Host:      $CCF_API_HOST"
echo "Project ID:    $CCF_PROJECT_ID"
echo "Console Name:  $CONSOLE_NAME"
echo ""

# Step 1: Get authentication token
echo "Step 1: Authenticating with CCF API..."
AUTH_RESPONSE=$(curl -s -X POST "https://${CCF_API_HOST}/api/v1/robot/auth" \
  -H "Content-Type: application/json" \
  -d "{
    \"accessKey\": \"${CCF_ACCESS_KEY}\",
    \"secretKey\": \"${CCF_SECRET_KEY}\"
  }")

TOKEN=$(echo "$AUTH_RESPONSE" | jq -r '.token // empty')

if [ -z "$TOKEN" ]; then
    echo "ERROR: Failed to authenticate with CCF API" >&2
    echo "Response: $AUTH_RESPONSE" >&2
    exit 1
fi

echo "✅ Authentication successful"
echo ""

# Step 2: List AWC consoles to find the console ID
echo "Step 2: Listing AWC consoles in project $CCF_PROJECT_ID..."
CONSOLES_RESPONSE=$(curl -s -X GET "https://${CCF_API_HOST}/api/v1/awc/consoles?projectId=${CCF_PROJECT_ID}" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/json")

echo "Consoles found:"
echo "$CONSOLES_RESPONSE" | jq -r '.data[]? | "  - ID: \(.id), Name: \(.name), Status: \(.status)"' 2>/dev/null || echo "  (Could not parse console list)"
echo ""

# Find the console ID by name
CONSOLE_ID=$(echo "$CONSOLES_RESPONSE" | jq -r ".data[]? | select(.name == \"${CONSOLE_NAME}\") | .id" 2>/dev/null || echo "")

if [ -z "$CONSOLE_ID" ]; then
    echo "⚠️  Console '${CONSOLE_NAME}' not found in CCF project ${CCF_PROJECT_ID}"
    echo ""
    echo "Available consoles:"
    echo "$CONSOLES_RESPONSE" | jq -r '.data[]? | "  - \(.name) (ID: \(.id))"' 2>/dev/null || echo "  (None or error parsing)"
    echo ""
    echo "The console may already be deleted, or the name might be different."
    echo "Check the CCF Web UI for the exact name."
    exit 0
fi

echo "Found console: ID=$CONSOLE_ID, Name=$CONSOLE_NAME"
echo ""

# Step 3: Delete the console
echo "Step 3: Deleting console ID $CONSOLE_ID..."
DELETE_RESPONSE=$(curl -s -w "\nHTTP_CODE:%{http_code}" -X DELETE \
  "https://${CCF_API_HOST}/api/v1/awc/consoles/${CONSOLE_ID}" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/json")

HTTP_CODE=$(echo "$DELETE_RESPONSE" | grep "HTTP_CODE:" | cut -d: -f2)
BODY=$(echo "$DELETE_RESPONSE" | sed '/HTTP_CODE:/d')

if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "204" ]; then
    echo "✅ Console deleted successfully!"
    echo ""
    echo "Response: $BODY"
elif [ "$HTTP_CODE" = "404" ]; then
    echo "⚠️  Console not found (may already be deleted)"
    echo "Response: $BODY"
else
    echo "ERROR: Failed to delete console (HTTP $HTTP_CODE)" >&2
    echo "Response: $BODY" >&2
    exit 1
fi

echo ""
echo "=================================="
echo "✅ CCF Cleanup Complete"
echo "=================================="
echo ""
echo "Next steps:"
echo "  1. Verify deletion in CCF Web UI"
echo "  2. Reinstall AWC console with fixed configuration"
echo ""

# AWC Console Installation Notes

## Issue Resolution - ImagePullBackOff Error

### Problem
AWC installation was failing with `ImagePullBackOff` error on the pre-install PSS labels job:
```
Failed to pull image: container.repository.cloudera.com/cloudera_thirdparty/hardened/kubectl:1.37.2-r0-202611011107: not found
```

### Root Cause
The kubectl image version `1.37.2-r0-202611011107` referenced in the AWC chart doesn't exist in the Cloudera registry. This appears to be a bug in AWC chart version `2.0.0-b.421`.

### Solution Applied
Disabled the PSS (Pod Security Standards) labels pre-install job by adding to `values.yaml`:
```yaml
pssLabels:
  enabled: false
```

This job is **not critical** for basic AWC functionality - it only labels the namespace with Pod Security Standards.

---

## Updated Configuration

### values.yaml Changes
1. ✅ **Disabled PSS labels job** - Skip the failing pre-install check
2. ✅ **Updated console domain** - Changed from `student01` to `student33`
3. ✅ **Added taikunSecret reference** - Points to `awc-taikun-secrets`

### Key Configuration Values
- **Student:** 33
- **Base Domain:** a19881.test.cldr.work
- **Console Domain:** student33.a19881.test.cldr.work
- **Certificate Profile ID:** 450
- **DNS Credential ID:** 255
- **Project ID:** 31934

---

## Prerequisites Verified

### ✅ Kubernetes Secrets (in awc-core namespace)
- `awc-console-registry-creds` - Registry pull credentials
- `container.repository.cloudera.com` - Registry alias
- `student33-route53-creds` - Route53 DNS credentials
- `awc-taikun-secrets` - CCF API credentials
- `ldap-bootstrap-credentials` - LDAP admin credentials

### ✅ CCF Certificate Profile
- **Profile ID:** 450
- **Content:** CCF cluster CA certificate (from `/tmp/ccf-ca-bundle/ccf-ca-bundle.pem`)
- **Purpose:** Allows AWC to authenticate to Kubernetes API server

---

## Installation Method

### Via CCF Web UI (Recommended)
1. Login to CCF: `https://ccf-preprod.internal.cloudera.com`
2. Navigate to your project (ID: 31934)
3. Deploy AWC Console using the updated `values.yaml`
4. CCF will handle the Helm installation with proper Taikun integration

### Via Helm CLI (Alternative)
```bash
# Navigate to install directory
cd /Users/wdailey/Source/edu/CHAMP-131_AWC/05-01-02_Install_AWC

# Install AWC Console
helm install student33-awc-console \
  oci://container.repository.cloudera.com/awc/cloudera-helm/awc-core/anywhere-cloud \
  --version 2.0.0-b.421 \
  -n awc-core \
  -f values.yaml
```

---

## Post-Installation Steps

### 1. Verify Deployment
```bash
# Watch pod status
kubectl -n awc-core get pods -w

# Check all resources
kubectl -n awc-core get all

# View AWC console logs
kubectl -n awc-core logs -l app.kubernetes.io/name=anywhere-cloud
```

### 2. Apply Marketplace Patch
After AWC console is running, apply the marketplace registry patch:
```bash
# Check current value
kubectl get secret awc-taikun-secrets -n awc-core \
  -o jsonpath='{.data.MARKETPLACE_REGISTRIES}' | base64 -d; echo

# Apply patch
kubectl patch secret awc-taikun-secrets -n awc-core -p '{"stringData": {"MARKETPLACE_REGISTRIES": "docker-private.infra.cloudera.com/cloudera/awc-marketplace/v2/int", "MARKETPLACE_SYNC_INTERVAL": "60"}}'

# Restart console
kubectl rollout restart deployment/awc-console -n awc-core
kubectl rollout status deployment/awc-console -n awc-core
```

### 3. Access AWC Console
```bash
# URL
https://console.student33.a19881.test.cldr.work

# Login credentials
Username: admin
Password: (from LDAP_PASSWORD in secrets)
```

### 4. Clear DNS Cache (macOS)
```bash
sudo dscacheutil -flushcache
sudo killall -HUP mDNSResponder
```

---

## Troubleshooting

### ImagePullBackOff Errors
If you see `ImagePullBackOff` on AWC console pods (not pre-install jobs):
```bash
# Verify registry credentials
kubectl -n awc-core get secret awc-console-registry-creds -o yaml

# Check pod events
kubectl -n awc-core describe pod <pod-name>

# Test registry access
kubectl run -it --rm test --image=container.repository.cloudera.com/cloudera/awc:2.0.0-b.421 \
  --overrides='{"spec":{"imagePullSecrets":[{"name":"awc-console-registry-creds"}]}}' \
  -n awc-core -- sh
```

### Certificate Errors
If AWC can't communicate with Kubernetes API:
```bash
# Verify CCF CA bundle was uploaded
# Check in CCF Web UI: Certificate Profiles → ID 450

# Verify certificate in Kubernetes
kubectl get configmap -n kube-system kube-root-ca.crt -o yaml

# Re-extract and upload if needed
cd /Users/wdailey/Source/edu/CHAMP-131_AWC/04-03-02_Kubeconfig
./ccf-ca-bundle.sh 33
# Then upload /tmp/ccf-ca-bundle/ccf-ca-bundle.pem to CCF
```

### DNS Resolution Issues
```bash
# Verify external-dns is running
kubectl -n external-dns get pods

# Check Route53 credentials
kubectl -n awc-core get secret student33-route53-creds

# Verify DNS records in Route53
aws route53 list-resource-record-sets \
  --hosted-zone-id Z03938622CM271M1MBTUB \
  --query "ResourceRecordSets[?contains(Name, 'student33')]"
```

### Console Not Accessible
1. Check pod status: `kubectl -n awc-core get pods`
2. Check service: `kubectl -n awc-core get svc`
3. Check ingress: `kubectl -n awc-core get ingress`
4. Verify DNS resolution: `nslookup console.student33.a19881.test.cldr.work`
5. Check certificate validity in CCF

---

## Known Issues

### Issue: PSS Labels Job Fails
- **Error:** `kubectl:1.37.2-r0-202611011107: not found`
- **Impact:** Pre-install job fails, blocks installation
- **Workaround:** Disable with `pssLabels.enabled: false`
- **Status:** Bug in AWC chart 2.0.0-b.421

### Issue: Marketplace Empty After Install
- **Cause:** Incorrect marketplace registry URL
- **Fix:** Apply marketplace patch (see Post-Installation Steps)
- **Jira:** Tracking ticket exists

---

## Files in This Directory

- `values.yaml` - Main Helm values configuration ⭐
- `awc_patch.txt` - Marketplace registry patch instructions
- `.env.example` - Environment variables template
- `set-awc-secrets.sh` - Script to create Kubernetes secrets
- `delete-ccf-console.sh` - Script to delete console from CCF API
- `INSTALL_NOTES.md` - This file

---

## References

- **AWC Documentation:** https://docs.cloudera.com/?tab=anywhere-cloud
- **CCF Web UI:** https://ccf-preprod.internal.cloudera.com
- **Chart Repository:** oci://container.repository.cloudera.com/awc/cloudera-helm/awc-core/anywhere-cloud
- **Chart Version:** 2.0.0-b.421
- **App Version:** 2.0.0-b.421

---

**Last Updated:** 2026-12-06
**Student:** 33
**Environment:** CCF Preprod / us-west-2

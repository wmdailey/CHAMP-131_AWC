# Exercise 04-01-03: Configure Trust and Certificates

This directory contains scripts for managing certificates required by AWC (Anywhere Cloud) installation.

## Overview: Two Certificate Types

AWC requires **two different types of certificates** for proper operation:

### 1. Web TLS Certificates (Browser Access)
- **Purpose:** Secure HTTPS connections from your browser to the AWC Console web interface
- **Domains:** `*.a19881.test.cldr.work`, `console.student<XX>.a19881.test.cldr.work`
- **Script:** `ccf-trust-bundle.sh`
- **When:** Can be created early, before cluster provisioning
- **Upload to:** CCF Certificate Profile (for web TLS)

### 2. Kubernetes CA Trust Bundle (API Authentication)
- **Purpose:** Allow AWC components to authenticate to the Kubernetes API server
- **Source:** Extracted from the running K8s cluster (`/etc/kubernetes/pki/ca.crt`)
- **Script:** `extract-k8s-ca-bundle.sh`
- **When:** After K8s cluster is READY (needs running cluster)
- **Upload to:** CCF Certificate Profile (for K8s API trust)

## Scripts in This Directory

### `ccf-trust-bundle.sh`
Creates self-signed certificates for the AWC Console web interface.

**Usage:**
```bash
./ccf-trust-bundle.sh
```

**Output:** Creates certificates in `/tmp/ccf-certs/`
- `rootCA.crt` - Root CA certificate
- `server.crt` - Server certificate  
- `server.key` - Private key
- `ccf-trust-bundle.pem` - Complete bundle

**When to run:** Early in the setup process, before or after cluster creation

### `extract-k8s-ca-bundle.sh` ⭐ NEW
Extracts the Kubernetes cluster's CA certificate for AWC-to-K8s authentication.

**Usage:**
```bash
# Interactive mode (prompts for student ID, uses kubectl)
./extract-k8s-ca-bundle.sh

# Specify student number (uses kubectl)
./extract-k8s-ca-bundle.sh 07

# Use SSH extraction from master node
./extract-k8s-ca-bundle.sh 07 --ssh <master-ip>

# Show help
./extract-k8s-ca-bundle.sh --help
```

**Features:**
- Prompts for student number if not provided as argument
- Uses kubectl by default (no kubeconfig path needed)
- If kubectl fails, offers to specify custom kubeconfig path
- Falls back to SSH extraction if kubectl unavailable

**Output:** Creates files in `/tmp/k8s-ca-bundle/`
- `k8s-cluster-ca.crt` - The K8s CA certificate
- `k8s-ca-bundle.pem` - Formatted for CCF upload
- `README.txt` - Upload instructions

**When to run:** After K8s cluster reaches READY state (exercise 04-03-02)

## Workflow: When to Run Each Script

```
┌─────────────────────────────────────────────────────────────┐
│ Setup Phase                                                  │
├─────────────────────────────────────────────────────────────┤
│ 1. Run ccf-trust-bundle.sh (web TLS certs)                 │
│    → Creates self-signed certs for browser access           │
│    → Optional: Can upload to CCF now or later               │
├─────────────────────────────────────────────────────────────┤
│ 2. Provision K8s cluster via CCF (exercise 04-03-02)       │
│    → Wait for cluster to reach READY state                  │
│    → Verify: kubectl cluster-info                           │
├─────────────────────────────────────────────────────────────┤
│ 3. Run extract-k8s-ca-bundle.sh (K8s CA cert) ⭐           │
│    → Extracts CA cert from running cluster                  │
│    → Creates k8s-ca-bundle.pem for CCF upload              │
├─────────────────────────────────────────────────────────────┤
│ 4. Upload K8s CA bundle to CCF Certificate Profile         │
│    → Login to CCF/Taikun UI                                 │
│    → Create/edit Certificate Profile                        │
│    → Upload k8s-ca-bundle.pem                              │
│    → Note the certificateProfileId (e.g., "450")           │
├─────────────────────────────────────────────────────────────┤
│ 5. Update values.yaml with certificateProfileId            │
│    → Edit 05-01-02_Install_AWC/values.yaml                 │
│    → Set dns.ccf.certificateProfileId: "450"               │
├─────────────────────────────────────────────────────────────┤
│ 6. Proceed with AWC installation (exercise 05-01-02)        │
│    → Helm install with updated values.yaml                  │
└─────────────────────────────────────────────────────────────┘
```

## Detailed Steps: Extract and Upload K8s CA Bundle

### Step 1: Verify Cluster is Ready
```bash
kubectl cluster-info
kubectl get nodes
```

Expected output: Cluster accessible, nodes in Ready state

### Step 2: Extract K8s CA Certificate
```bash
cd /path/to/CHAMP-131_AWC/04-01-03_Config_Trust

# Interactive mode (prompts for student number)
./extract-k8s-ca-bundle.sh

# Or specify student number directly
./extract-k8s-ca-bundle.sh 07
```

The script will:
- Prompt for your student number (if not provided)
- Use kubectl to extract the CA cert from your cluster
- If kubectl fails, offer to specify a custom kubeconfig path
- Verify the certificate format
- Create `/tmp/k8s-ca-bundle/` with required files

**Alternative SSH method** (if kubectl unavailable):
```bash
# Replace <master-ip> with your K8s master node IP
./extract-k8s-ca-bundle.sh 07 --ssh <master-ip>
```

### Step 3: Upload to CCF Certificate Profile

1. **Login to CCF/Taikun UI:**
   ```
   https://ccf-preprod.internal.cloudera.com
   ```

2. **Navigate to Certificate Profiles:**
   - Menu → Certificate Profiles → Create New (or Edit Existing)

3. **Configure the profile:**
   - **Name:** `student<XX>-k8s-ca-trust` (use your student number)
   - **Type:** Trust Bundle / CA Certificate
   - **Upload file:** `/tmp/k8s-ca-bundle/k8s-ca-bundle.pem`

4. **Save and note the ID:**
   - After saving, note the `certificateProfileId` (e.g., "450")
   - You'll need this for values.yaml

### Step 4: Update values.yaml
```bash
cd ../05-01-02_Install_AWC
vi values.yaml
```

Update the certificateProfileId:
```yaml
dns:
  baseDomain: "a19881.test.cldr.work"
  consoleDomain: "student01.a19881.test.cldr.work"
  certManagerNamespace: ccf-cert-manager
  ccf:
    dnsCredentialId: "255"        
    certificateProfileId: "450"   # ← Update with your profile ID
```

### Step 5: Verify Configuration
```bash
# Review the bundle files
ls -lh /tmp/k8s-ca-bundle/
cat /tmp/k8s-ca-bundle/README.txt

# Verify certificate details
openssl x509 -in /tmp/k8s-ca-bundle/k8s-cluster-ca.crt -text -noout
```

## Troubleshooting

### "kubectl cannot connect to cluster"
**Cause:** Kubeconfig not configured or cluster not accessible

**Solution:**

The script will automatically prompt you to specify a custom kubeconfig path if the default doesn't work. You can also:

```bash
# Verify cluster access with default config
kubectl cluster-info

# If kubeconfig is in a custom location, the script will prompt for it
./extract-k8s-ca-bundle.sh 07

# Or use SSH method instead:
./extract-k8s-ca-bundle.sh 07 --ssh <master-ip>
```

### "No certificate-authority-data found in kubeconfig"
**Cause:** Kubeconfig references file path instead of embedded certificate

**Solution:** Use SSH method to extract directly from master node
```bash
./extract-k8s-ca-bundle.sh 07 --ssh <master-ip>
```

### AWC Installation Fails with Certificate Errors
**Symptoms:**
- Pods fail to start with certificate verification errors
- Logs show "x509: certificate signed by unknown authority"
- AWC cannot communicate with K8s API

**Solution:**
1. Verify K8s CA bundle was uploaded to CCF Certificate Profile
2. Check certificateProfileId in values.yaml matches CCF
3. Re-run extract script to get fresh certificate:
   ```bash
   ./extract-k8s-ca-bundle.sh 07
   ```
4. Upload new bundle to CCF and retry AWC installation

### Certificate Expired
**Cause:** K8s cluster CA certificate has expired

**Solution:**
1. Renew K8s cluster certificates (cluster admin task)
2. Re-extract CA bundle after renewal
3. Upload new bundle to CCF
4. Restart AWC components

## Important Notes

⚠️  **Two Different Certificate Types:**
- Web TLS certs (from `ccf-trust-bundle.sh`) - for browser access
- K8s CA cert (from `extract-k8s-ca-bundle.sh`) - for API authentication
- Both are needed, but serve different purposes

⚠️  **Timing Matters:**
- Web TLS certs can be created anytime
- K8s CA cert MUST be extracted from a running cluster
- Extract K8s CA cert BEFORE AWC installation

⚠️  **Certificate Validity:**
- Self-signed web certs are valid for 2 years (from creation)
- K8s CA cert validity matches your cluster's CA (usually 10 years)
- Monitor expiration dates and renew before expiry

⚠️  **Security:**
- Keep private keys (`server.key`, `rootCA.key`) secure
- Never commit certificates to git
- Use for LAB/TRAINING environments only

## Script Arguments

### `extract-k8s-ca-bundle.sh`
- **Student number:** Can be passed as first argument or will prompt interactively
- **Extraction method:** kubectl (default) or `--ssh <master-ip>`

Examples:
```bash
# Interactive - will prompt for student number
./extract-k8s-ca-bundle.sh

# With student number specified
./extract-k8s-ca-bundle.sh 07

# SSH extraction method
./extract-k8s-ca-bundle.sh 07 --ssh 10.80.128.50
```

### `ccf-trust-bundle.sh`
Respects the `STUDENT_NUMBER` environment variable (edit the script to change defaults).

## Files Created

### Web TLS Certificates (`ccf-trust-bundle.sh`)
```
/tmp/ccf-certs/
├── rootCA.crt              Root CA certificate
├── rootCA.key              Root CA private key (keep secure!)
├── server.crt              Server certificate
├── server.key              Server private key (keep secure!)
├── server.csr              Certificate signing request
├── san.cnf                 SAN configuration
├── ccf-trust-bundle.pem    Complete bundle for CCF
└── README.txt              Instructions
```

### K8s CA Bundle (`extract-k8s-ca-bundle.sh`)
```
/tmp/k8s-ca-bundle/
├── k8s-cluster-ca.crt      Kubernetes CA certificate
├── k8s-ca-bundle.pem       Formatted for CCF upload
└── README.txt              Upload instructions
```

## Next Steps

After completing this exercise:
1. ✅ Web TLS certificates created
2. ✅ K8s cluster provisioned and READY
3. ✅ K8s CA certificate extracted
4. ✅ CA bundle uploaded to CCF Certificate Profile
5. ✅ values.yaml updated with certificateProfileId

**→ Proceed to Exercise 05-01-02: Install AWC**

## References

- [AWC Installation Guide](https://docs.cloudera.com/anywhere-cloud/)
- [CCF Certificate Profiles Documentation](https://docs.cloudera.com/cloud-factory/)
- [Kubernetes PKI Certificates](https://kubernetes.io/docs/setup/best-practices/certificates/)

## Support

If you encounter issues:
1. Check the README.txt files in output directories
2. Verify cluster connectivity: `kubectl cluster-info`
3. Review certificate validity: `openssl x509 -in <cert> -text -noout`
4. Contact your instructor or training team

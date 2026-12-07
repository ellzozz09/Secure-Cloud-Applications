# Container Security Notes

## libzstd1 Security Update

The runtime Docker image explicitly upgrades the Debian `libzstd1`
package to receive the security-fixed package version.

- **CVE:** CVE-2026-124851
- **Base image version before upgrade (verified):** `1.5.7+dfsg-1`
- **Affected Debian Trixie version:** `1.5.7+dfsg-1`
- **Verified fixed version:** `1.5.7+dfsg-1+deb13u1`
- **Dockerfile action:** `apt-get install --only-upgrade libzstd1`
- **Verification:** Rebuilt the image without cache and queried the
  installed package using `dpkg-query`.
- **Verified result:** `libzstd1 1.5.7+dfsg-1+deb13u1`

The package version was verified inside the locally built Docker image
`depi-worker-cve-check`. This confirms the package version in that image;
it does not claim that the image has zero vulnerabilities.

No AWS resources were created or deployed as part of this verification.

#!/usr/bin/env bash
# ==============================================================================
# install-opencode.sh: Official OpenCode CLI Binary (Linux x86_64 glibc)
# ==============================================================================
set -oue pipefail

REPO="anomalyco/opencode"
ASSET_NAME="opencode-linux-x64.tar.gz"
INSTALL_PATH="/usr/bin/opencode"

echo "=== [OpenCode] Installing Official OpenCode CLI into ${INSTALL_PATH} ==="

# Confirm target architecture matches the Linux x86_64 release asset
ARCH="$(uname -m)"
if [[ "${ARCH}" != "x86_64" ]]; then
    echo "ERROR: Unsupported architecture '${ARCH}'. Expected 'x86_64' for ${ASSET_NAME}." >&2
    exit 1
fi

# Verify required build-time utilities are available
for cmd in curl tar sha256sum install mktemp readlink; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: Required command '${cmd}' not found in PATH." >&2
        exit 1
    fi
done

# Stage all downloads and verification artifacts in an isolated temp directory
TMP_DIR="$(mktemp -d /tmp/opencode-install.XXXXXX)"
trap 'rm -rf "${TMP_DIR}"' EXIT

CURL_OPTS=(
    --fail
    --silent
    --show-error
    --location
    --retry 3
    --retry-delay 2
    --connect-timeout 15
    --max-time 300
)

# Resolve the latest release tag via HTTP redirect (avoids GitHub REST API rate limits
# and prevents any race condition between downloading SHA256SUMS and the tarball)
echo "--> Resolving latest upstream release tag for ${REPO}..."
LATEST_URL="$(curl "${CURL_OPTS[@]}" --head --output /dev/null --write-out '%{url_effective}' "https://github.com/${REPO}/releases/latest")"
RELEASE_TAG="${LATEST_URL##*/}"

if [[ -z "${RELEASE_TAG}" || "${RELEASE_TAG}" == "latest" || ! "${RELEASE_TAG}" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+ ]]; then
    echo "ERROR: Failed to resolve a valid OpenCode release tag from '${LATEST_URL}'." >&2
    exit 1
fi
echo "  - Resolved release tag: ${RELEASE_TAG}"

BASE_DOWNLOAD_URL="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"

echo "--> Downloading ${ASSET_NAME} and SHA256SUMS..."
curl "${CURL_OPTS[@]}" -o "${TMP_DIR}/SHA256SUMS" "${BASE_DOWNLOAD_URL}/SHA256SUMS"
curl "${CURL_OPTS[@]}" -o "${TMP_DIR}/${ASSET_NAME}" "${BASE_DOWNLOAD_URL}/${ASSET_NAME}"

# Verify archive integrity against the upstream SHA256SUMS manifest
echo "--> Verifying SHA-256 checksum for ${ASSET_NAME}..."
grep -E "^[0-9a-fA-F]{64}[[:space:]]+(\./)?${ASSET_NAME}$" "${TMP_DIR}/SHA256SUMS" > "${TMP_DIR}/expected.sha256"

if [[ "$(wc -l < "${TMP_DIR}/expected.sha256")" -ne 1 ]]; then
    echo "ERROR: Could not locate a unique SHA-256 entry for '${ASSET_NAME}' in SHA256SUMS." >&2
    exit 1
fi

(
    cd "${TMP_DIR}"
    sha256sum -c expected.sha256
)

# Extract archive and install the standalone binary atomically into immutable /usr/bin
echo "--> Extracting ${ASSET_NAME}..."
mkdir -p "${TMP_DIR}/extract"
tar -xzf "${TMP_DIR}/${ASSET_NAME}" -C "${TMP_DIR}/extract"

if [[ ! -f "${TMP_DIR}/extract/opencode" ]]; then
    echo "ERROR: Expected binary 'opencode' not found at root of ${ASSET_NAME}." >&2
    ls -la "${TMP_DIR}/extract" >&2
    exit 1
fi

echo "--> Installing binary to ${INSTALL_PATH} (mode 0755)..."
install -Dm0755 "${TMP_DIR}/extract/opencode" "${INSTALL_PATH}"

# Deterministic build-time smoke tests (isolated HOME to guarantee zero residue in /root)
# Note: On Fedora 42+ / Bazzite, /usr/sbin is merged into /usr/bin (/usr/sbin -> bin), so
# root's PATH may resolve 'opencode' as /usr/sbin/opencode; compare canonical paths & inodes.
echo "--> Running OpenCode verification smoke tests..."
RESOLVED_BIN="$(command -v opencode)"
CANONICAL_BIN="$(readlink -f "${RESOLVED_BIN}")"
CANONICAL_INSTALL="$(readlink -f "${INSTALL_PATH}")"
if [[ ! "${RESOLVED_BIN}" -ef "${INSTALL_PATH}" || "${CANONICAL_BIN}" != "${CANONICAL_INSTALL}" ]]; then
    echo "ERROR: 'command -v opencode' resolved to '${RESOLVED_BIN}' (canonical: '${CANONICAL_BIN}'), expected '${CANONICAL_INSTALL}'." >&2
    exit 1
fi
echo "  - Verified PATH resolution: ${RESOLVED_BIN} -> ${CANONICAL_BIN}"

if [[ ! -x "${INSTALL_PATH}" ]]; then
    echo "ERROR: ${INSTALL_PATH} is not executable." >&2
    exit 1
fi

mkdir -p "${TMP_DIR}/smoke-home"
HOME="${TMP_DIR}/smoke-home" "${INSTALL_PATH}" --version

echo "=== [OpenCode] Installation and Verification Complete ==="

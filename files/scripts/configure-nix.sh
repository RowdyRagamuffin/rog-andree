#!/usr/bin/env bash
# ==============================================================================
# configure-nix.sh: Configure and Verify Native Fedora Nix for Atomic/bootc
# ==============================================================================
set -oue pipefail

NIX_CONF="/etc/nix/nix.conf"

echo "=== [Nix] Configuring and Verifying Immutable Nix Environment ==="

# 1. Verify required Nix binaries and sandbox shell installed via type: dnf
for bin in /usr/bin/nix /usr/bin/nix-daemon /usr/bin/nix-store /usr/bin/nix-instantiate /usr/bin/busybox; do
    if [[ ! -x "${bin}" ]]; then
        echo "ERROR: Expected executable '${bin}' not found." >&2
        exit 1
    fi
done

# 2. Ensure /nix mountpoint exists in the immutable composefs root image
if [[ ! -d /nix ]]; then
    echo "--> Creating /nix mountpoint directory in container rootfs..."
    mkdir -p -m 0755 /nix
fi

# 3. Verify and harden /etc/nix/nix.conf (preserve Fedora defaults, ensure flakes + wheel trust)
if [[ ! -f "${NIX_CONF}" ]]; then
    echo "ERROR: Expected Fedora Nix configuration at ${NIX_CONF}, but file is missing." >&2
    exit 1
fi

if ! grep -Eq '^[[:space:]]*experimental-features[[:space:]]*=.*flakes' "${NIX_CONF}"; then
    echo "--> Enabling nix-command and flakes in ${NIX_CONF}..."
    printf '\nexperimental-features = nix-command flakes\n' >> "${NIX_CONF}"
fi

if ! grep -Eq '^[[:space:]]*trusted-users[[:space:]]*=' "${NIX_CONF}"; then
    echo "--> Granting wheel group trusted-users access in ${NIX_CONF}..."
    printf '\n# Allow wheel administrators to use flake nixConfig and substituters\ntrusted-users = root @wheel\n' >> "${NIX_CONF}"
fi

# 4. Verify atomic persistence units and tmpfiles drop-ins are installed
for unit_or_conf in \
    /usr/lib/systemd/system/nix-var-init.service \
    /usr/lib/systemd/system/nix.mount \
    /usr/lib/systemd/system/nix-daemon.service \
    /usr/lib/tmpfiles.d/nix-atomic.conf; do
    if [[ ! -f "${unit_or_conf}" ]]; then
        echo "ERROR: Missing required Nix atomic unit/config: ${unit_or_conf}" >&2
        exit 1
    fi
done

# 5. Verify systemd unit enablement state (offline container-safe check)
for enabled_unit in nix.mount nix-daemon.service; do
    if ! systemctl is-enabled "${enabled_unit}" >/dev/null 2>&1; then
        echo "ERROR: Expected systemd unit '${enabled_unit}' to be enabled." >&2
        exit 1
    fi
    echo "  - [enabled] ${enabled_unit}"
done

# 6. Build-time offline CLI smoke tests (isolated HOME to leave zero residue in /root)
TMP_DIR="$(mktemp -d /tmp/nix-smoke.XXXXXX)"
trap 'rm -rf "${TMP_DIR}"' EXIT
mkdir -p "${TMP_DIR}/smoke-home"

echo "--> Running offline Nix CLI verification..."
HOME="${TMP_DIR}/smoke-home" /usr/bin/nix --version
HOME="${TMP_DIR}/smoke-home" /usr/bin/nix-store --version

echo "=== [Nix] Immutable Nix Configuration and Verification Complete ==="

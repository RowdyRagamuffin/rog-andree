#!/usr/bin/env bash
# ==============================================================================
# install-ansible-suite.sh: Official Ansible Dev & Testing Suite (Isolated uv)
# ==============================================================================
set -oue pipefail

VENV_DIR="/usr/lib/ansible-dev-tools"
BIN_DIR="/usr/bin"
SYSTEM_PYTHON="/usr/bin/python3"

echo "=== [Ansible Suite] Installing Isolated ansible-dev-tools into ${VENV_DIR} ==="

# Verify prerequisites installed by the preceding DNF module
if ! command -v uv >/dev/null 2>&1; then
    echo "ERROR: 'uv' not found in PATH. Ensure 'uv' is installed via type: dnf first." >&2
    exit 1
fi

if [[ ! -x "${SYSTEM_PYTHON}" ]]; then
    echo "ERROR: System Python interpreter not found at ${SYSTEM_PYTHON}." >&2
    exit 1
fi

# Isolate uv cache in a temporary directory and guarantee cleanup on exit
UV_CACHE_DIR="$(mktemp -d /tmp/uv-ansible-cache.XXXXXX)"
export UV_CACHE_DIR
export UV_PYTHON_PREFERENCE="only-system"
export UV_PYTHON_DOWNLOADS="never"
export UV_LINK_MODE="copy"
trap 'rm -rf "${UV_CACHE_DIR}"' EXIT

# Create an isolated virtual environment bound strictly to immutable /usr/bin/python3
# so non-root users can execute it cleanly on OSTree/bootc without /root/ dependencies.
echo "--> Creating isolated uv virtual environment at ${VENV_DIR}..."
uv venv --clear --python "${SYSTEM_PYTHON}" "${VENV_DIR}"

# Install the official upstream ansible-dev-tools meta-package into the isolated venv
echo "--> Installing ansible-dev-tools into ${VENV_DIR}..."
uv pip install --python "${VENV_DIR}/bin/python" ansible-dev-tools

# Ensure world-readable and executable permissions across the sealed /usr/lib tree
echo "--> Normalizing permissions on ${VENV_DIR}..."
chmod -R a+rX "${VENV_DIR}"

# Symlink ansible-dev-tools CLI binaries into /usr/bin without colliding with RPM-owned files
echo "--> Symlinking ansible-dev-tools CLI binaries into ${BIN_DIR}..."
REQUIRED_DEV_BINS=(
    adt
    ade
    ansible-lint
    ansible-navigator
    molecule
    ansible-builder
    ansible-creator
    ansible-sign
)

OPTIONAL_DEV_BINS=(
    ansible-dev-environment
)

link_venv_binary() {
    local bin_name="$1"
    local required="$2"
    local src="${VENV_DIR}/bin/${bin_name}"
    local dst="${BIN_DIR}/${bin_name}"

    if [[ ! -x "${src}" ]]; then
        if [[ "${required}" == "true" ]]; then
            echo "ERROR: Expected binary '${bin_name}' was not found in ${VENV_DIR}/bin." >&2
            exit 1
        fi
        echo "  - [skip] Optional binary '${bin_name}' not provided in ${VENV_DIR}/bin."
        return 0
    fi

    if [[ -e "${dst}" || -L "${dst}" ]]; then
        echo "  - [preserve] ${dst} already exists (RPM/system-owned); skipping symlink."
        return 0
    fi

    ln -s "${src}" "${dst}"
    echo "  - [linked] ${dst} -> ${src}"
}

for bin_name in "${REQUIRED_DEV_BINS[@]}"; do
    link_venv_binary "${bin_name}" "true"
done

for bin_name in "${OPTIONAL_DEV_BINS[@]}"; do
    link_venv_binary "${bin_name}" "false"
done

# Build-time verification smoke tests for both RPM-native and isolated dev-tools layers
echo "--> Running Ansible Suite verification smoke tests..."
ansible --version
ansible-playbook --version
ansible-vault --version
ansible-galaxy --version
yamllint --version
sshpass -V
python3 -c "import jmespath, netaddr, passlib, dns, docker, argcomplete; print('[OK] RPM Ansible controller Python dependencies verified!')"
adt --version
ade --version
ansible-lint --version
ansible-navigator --version
molecule --version
ansible-builder --version
ansible-creator --version
ansible-sign --version
if command -v ansible-dev-environment >/dev/null 2>&1; then
    ansible-dev-environment --version
fi

echo "=== [Ansible Suite] Installation and Verification Complete ==="

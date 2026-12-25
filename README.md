# ROG Andree: Custom Universal Blue OS for ASUS ROG Ally / Handheld

[![Build Custom Image](https://github.com/RowdyRagamuffin/rog-andree/actions/workflows/build.yml/badge.svg)](https://github.com/RowdyRagamuffin/rog-andree/actions/workflows/build.yml)
[![Container Image](https://img.shields.io/badge/GHCR-rog--andree%3Alatest-blue?logo=docker)](https://github.com/RowdyRagamuffin/rog-andree/pkgs/container/rog-andree)
[![Cosign Verified](https://img.shields.io/badge/Cosign-Signed-green?logo=sigstore)](https://github.com/RowdyRagamuffin/rog-andree/blob/main/cosign.pub)

A declarative, immutable client operating system image built for **ASUS ROG Ally / handheld gaming** and desktop productivity. Based on **Universal Blue (`bazzite-deck-gnome:stable`)** via [BlueBuild](https://blue-build.org), continuously compiled and cryptographically attested on GitHub Actions, and deployed atomically via `rpm-ostree` / `bootc`.

---

## Architecture & Hardware Integration

```mermaid
flowchart TD
    subgraph Client["Client: ASUS ROG Ally / Handheld"]
        A1["Active Booted OS\n(rpm-ostree / bootc)"]
        A2["Pinned Fallback OS\n(ostree admin pin 1)"]
        A3["Bazzite Deck GNOME\n(Gamescope + Handheld Stack)"]
    end

    subgraph GitHubSupplyChain["GitHub & Container Registry"]
        B1["BlueBuild Automation\n(.github/workflows/build.yml)"]
        B2["Cosign Cryptographic Attestation\n(Sigstore Key Pair)"]
        B3["GHCR OCI Registry\nghcr.io/rowdyragamuffin/rog-andree:latest"]
    end

    subgraph SyncthingStorage["Continuous Synchronization Pool"]
        C1["Home Server (servegio)\nServer/rog-andree/"]
    end

    C1 <==>|Syncthing Sync| Client
    C1 -->|git push| B1
    B1 --> B2
    B2 --> B3
    B3 -->|rpm-ostree rebase / upgrade| A1
    A1 -.->|Emergency Fallback| A2
```

### Core Platform Stack:
- **Base Image:** `ghcr.io/ublue-os/bazzite-deck-gnome:stable` providing the Bazzite kernel, Gamescope session, Handheld Daemon (HHD) / ROG Ally controller & TDP support, and GNOME desktop environment.
- **Networking & Synchronization:** Tailscale VPN (`tailscaled.service` enabled), Syncthing built into the immutable root, and Proton VPN (`com.protonvpn.www` via Flathub).
- **Development & Productivity:** Custom CLI/Python tooling (`uv`, `python3-pip`, `neovim`, `starship`), official **OpenCode CLI** (`/usr/bin/opencode` from verified `anomalyco/opencode` Linux `x86_64` releases), native Microsoft Visual Studio Code (`code` RPM from Microsoft's official repo, with `/usr/lib/environment.d/90-vscode-compile-cache.conf` setting `NODE_DISABLE_COMPILE_CACHE=1` to prevent Node 24 Extension Host deadlocks on Fedora 45), and native Brave Browser plus Flathub Flatpak suites (including Proton Mail).
- **Full Ansible Control Node & Dev Suite:**
  - **Native Fedora RPM Control-Node Layer (`type: dnf`):** `ansible` (`ansible-core` + curated community collections including `community.docker`, `community.general`, `ansible.posix`), `yamllint`, `sshpass`, and controller Python plugin/filter dependencies (`python3-jmespath`, `python3-netaddr`, `python3-passlib`, `python3-dnspython`, `python3-docker`, `python3-argcomplete`).
  - **Isolated Official `ansible-dev-tools` Layer (`/usr/lib/ansible-dev-tools` via `uv`):** `adt`, `ade` (`ansible-dev-environment`), `ansible-lint`, `ansible-navigator`, `molecule`, `ansible-builder`, `ansible-creator`, and `ansible-sign` cleanly symlinked into `/usr/bin/` with zero RPM/PyPI `site-packages` collisions.
- **Native Nix Environment (`nix` + `nix-daemon` with Flakes):**
  - **Official Fedora RPMs (`type: dnf`):** `nix`, `nix-daemon`, `nix-legacy`, and `busybox` (sandbox shell) installed cleanly into immutable `/usr`, with `experimental-features = nix-command flakes` and `trusted-users = root @wheel` configured in `/etc/nix/nix.conf`.
  - **Immutable Root Persistence (`composefs` / `bootc` & SELinux safe):** `nix-var-init.service` provisions `/var/nix` on first boot, `nix.mount` bind-mounts `/var/nix` -> `/nix` before `local-fs.target`, `/usr/lib/tmpfiles.d/nix-atomic.conf` initializes `/nix/store` (`1775 root:nixbld`) and Nix state directories, and `nix-daemon.service` runs directly under `unconfined_service_t` (with `nix-daemon.socket` disabled to avoid `init_t` SELinux socket denials on `var_t`). Ready out-of-the-box for `nix develop`, `nix flake check`, `nixos-anywhere`, `nixos-rebuild`, `sops`, and `age`.

---

## Cryptographic Supply Chain & Public Verification

All container images are cryptographically signed using **Cosign** (Sigstore).

- **Public Key (`cosign.pub`):** Committed directly to the root of this repository. It is standard cryptographic practice for public keys to be publicly accessible, enabling container runtimes, package managers, and end devices to verify the authenticity and integrity of image digests.
- **Private Key (`SIGNING_SECRET`):** Maintained strictly confidential inside GitHub Repository Secrets, protected with automated CRLF line sanitization.

To manually verify the published container image:
```bash
cosign verify --key cosign.pub ghcr.io/rowdyragamuffin/rog-andree:latest
```

---

## Installation & Deployment Runbook

### 1. Safety Pinning (Pre-Rebase)
Before rebasing your operating system, pin your existing working deployment so it remains available in your GRUB bootloader:

```bash
# Check existing deployment index
rpm-ostree status

# Pin your active booted deployment
sudo ostree admin pin 0
```
*(If you have already initiated a rebase and it is staged at index 0, pin index 1 instead: `sudo ostree admin pin 1`).*

---

### 2. Initial Rebase to `rog-andree`
Pull and stage the custom immutable container image:

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/rowdyragamuffin/rog-andree:latest
```

*(After the first rebase, you may switch to the signed reference:)*
```bash
rpm-ostree rebase ostree-image-signed:docker://ghcr.io/rowdyragamuffin/rog-andree:latest
```

---

### 3. Reboot into the New Image
Once staging completes, reboot into your tailored `rog-andree` environment:

```bash
systemctl reboot
```

---

### 4. Post-Boot Sanity Checks

Open a terminal on your newly booted system to verify image and service health:

1. **Verify Active Deployment:**
   ```bash
   rpm-ostree status
   ```

2. **Verify Enabled Network Services:**
   ```bash
   systemctl status tailscaled.service
   ```

3. **Verify Full Ansible Suite:**
   ```bash
   ansible --version
   adt --version
   ```

4. **Verify OpenCode CLI:**
   ```bash
   which opencode
   opencode --version
   ```

5. **Verify Nix Environment & Persistence:**
   ```bash
   findmnt /nix
   systemctl status nix.mount nix-daemon.service
   nix --version
   nix flake --help >/dev/null && echo "Flakes enabled!"
   ```

---

## Routine Maintenance & Atomic Rollback

### Staged OS Upgrades
Whenever this repository compiles a new build, pull updates with a single command:
```bash
rpm-ostree upgrade
systemctl reboot
```

### Zero-Penalty Atomic Rollback
If any upstream kernel update or package dependency regresses:
```bash
# Atomic rollback to your prior working deployment
rpm-ostree rollback
systemctl reboot
```
*Alternatively, hold Shift/Esc at boot to open the GRUB menu and select your prior pinned deployment.*

---

## Repository Structure

```
Server/rog-andree/
├── recipes/
│   └── recipe.yml                 # Declarative BlueBuild image specification
├── files/
│   ├── dnf/
│   │   └── vscode.repo                 # Official Microsoft VS Code DNF repository
│   ├── system/
│   │   └── usr/lib/
│   │       ├── environment.d/
│   │       │   └── 90-vscode-compile-cache.conf # Disables Node 24 compile cache for VS Code stability
│   │       ├── systemd/system/
│   │       │   ├── nix-var-init.service # Initializes persistent /var/nix before mount on first boot
│   │       │   └── nix.mount           # Bind-mounts /var/nix -> /nix on immutable root
│   │       └── tmpfiles.d/
│   │           └── nix-atomic.conf     # Provisions /nix/store and /nix/var/nix permissions inside /var/nix
│   └── scripts/
│       ├── install-python-libraries.sh # System-wide Python automation libraries
│       ├── install-ansible-suite.sh    # Isolated uv ansible-dev-tools suite
│       ├── install-opencode.sh         # Official OpenCode CLI binary (SHA-256 verified)
│       └── configure-nix.sh            # Configures /etc/nix/nix.conf (flakes + wheel trust) & build-time smoke tests
├── .github/
│   └── workflows/
│       └── build.yml              # GitHub Actions automated build & Cosign signing
├── scripts/
│   ├── validate.sh                # Pre-push validation & secret leak scanner
│   └── sync_to_github.sh          # Native git push dispatcher
├── cosign.pub                     # Sigstore public key for image verification
└── README.md                      # Operational handover and system documentation
```

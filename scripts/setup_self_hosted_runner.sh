#!/usr/bin/env bash
# Helper to register an optional, non-root GitHub Self-Hosted Actions Runner on YOUR own Linux/WSL2 machine.
# Self-hosted runners consume ZERO GitHub Actions Free Tier minutes even on private repositories.
#
# Security rules:
# - Only use on a private repository you own with no untrusted contributors.
# - Never commit registration tokens; pass RUNNER_TOKEN at runtime via env var or prompt.
# - Keep `build-sovereign-preview.yml` (signing secrets) isolated from untrusted runners.
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/dominiccabronn-creator/GymMane-build}"
RUNNER_DIR="${RUNNER_DIR:-$HOME/actions-runner-gymmane}"
RUNNER_NAME="${RUNNER_NAME:-sovereign-local-$(hostname -s)}"
RUNNER_LABELS="${RUNNER_LABELS:-self-hosted,linux,sovereign-audit}"
RUNNER_VERSION="${RUNNER_VERSION:-2.323.0}"

if [[ "$(id -u)" -eq 0 ]]; then
  echo "ERROR: Do not run as root. Run as a regular non-root user." >&2
  exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
  x86_64) RUNNER_ARCH="x64" ;;
  aarch64|arm64) RUNNER_ARCH="arm64" ;;
  *) echo "Unsupported CPU architecture: $ARCH" >&2; exit 1 ;;
esac

if [[ -z "${RUNNER_TOKEN:-}" ]]; then
  echo "Generate a short-lived runner registration token in GitHub:"
  echo "  ${REPO_URL}/settings/actions/runners/new"
  read -r -s -p "Paste registration token (hidden): " RUNNER_TOKEN
  echo ""
fi

if [[ -z "$RUNNER_TOKEN" ]]; then
  echo "ERROR: Empty registration token." >&2
  exit 1
fi

mkdir -p "$RUNNER_DIR"
cd "$RUNNER_DIR"

TARBALL="actions-runner-linux-${RUNNER_ARCH}-${RUNNER_VERSION}.tar.gz"
if [[ ! -x ./config.sh ]]; then
  curl -fsSL "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/${TARBALL}" -o "$TARBALL"
  tar xzf "$TARBALL"
  rm -f "$TARBALL"
fi

./config.sh \
  --url "$REPO_URL" \
  --token "$RUNNER_TOKEN" \
  --name "$RUNNER_NAME" \
  --labels "$RUNNER_LABELS" \
  --unattended \
  --replace

unset RUNNER_TOKEN

echo ""
echo "Runner registered at: $RUNNER_DIR (labels: $RUNNER_LABELS)"
echo "Start interactively:   cd \"$RUNNER_DIR\" && ./run.sh"
echo "Or install as service: cd \"$RUNNER_DIR\" && sudo ./svc.sh install && sudo ./svc.sh start"
echo ""
echo "To route unsigned audit jobs to this runner (0 GitHub Actions minutes),"
echo "change 'runs-on: ubuntu-latest' -> 'runs-on: [self-hosted, sovereign-audit]' in .github/workflows/audit-sovereign.yml."

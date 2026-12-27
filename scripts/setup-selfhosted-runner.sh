#!/usr/bin/env bash
# Register this Mac as a self-hosted GitHub Actions runner.
#
# Why: a hosted `xcode-27` runner spends 5-10 minutes in the queue before the
# first step runs, and every build starts from a cold DerivedData. A local
# runner removes the queue entirely and keeps the module cache, SPM checkouts
# and DerivedData warm between runs.
#
# Usage (on the Mac that has Xcode 27):
#   GITHUB_PAT=ghp_xxx ./scripts/setup-selfhosted-runner.sh havenokarma/livecontainer
#   GITHUB_PAT=ghp_xxx ./scripts/setup-selfhosted-runner.sh havenokarma/penumbra
#
# The PAT needs `repo` (or `administration:write` for fine-grained tokens).
# After the runner is online, set the repository variable so the workflows use
# it:  gh variable set MACOS_RUNNER --body "self-hosted" -R <owner>/<repo>
set -euo pipefail

REPO="${1:-}"
if [ -z "$REPO" ]; then
    echo "usage: GITHUB_PAT=<token> $0 <owner>/<repo>" >&2
    exit 2
fi
: "${GITHUB_PAT:?set GITHUB_PAT to a token with repo/admin rights}"

LABELS="self-hosted,macOS,ARM64,xcode-27"
RUNNER_VERSION="${RUNNER_VERSION:-2.335.0}"
RUNNER_DIR="${RUNNER_DIR:-$HOME/actions-runner}"
RUNNER_NAME="${RUNNER_NAME:-$(hostname -s)-ios}"

echo "==> architecture check"
ARCH="$(uname -m)"
case "$ARCH" in
    arm64) PKG_ARCH="arm64" ;;
    x86_64) PKG_ARCH="x64" ;;
    *) echo "unsupported arch $ARCH" >&2; exit 1 ;;
esac

echo "==> Xcode"
xcode-select -p
xcodebuild -version || echo "warn: xcodebuild missing"

echo "==> registration token"
TOKEN="$(curl -fsS -X POST \
    -H "Authorization: token $GITHUB_PAT" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO/actions/runners/registration-token" \
    | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')"

echo "==> downloading runner $RUNNER_VERSION ($PKG_ARCH)"
mkdir -p "$RUNNER_DIR"
cd "$RUNNER_DIR"
if [ ! -f ./config.sh ]; then
    curl -fsSL -o runner.tar.gz \
        "https://github.com/actions/runner/releases/download/v$RUNNER_VERSION/actions-runner-osx-$PKG_ARCH-$RUNNER_VERSION.tar.gz"
    tar xzf runner.tar.gz
    rm -f runner.tar.gz
fi

echo "==> configuring runner '$RUNNER_NAME' for $REPO"
./config.sh --unattended \
    --url "https://github.com/$REPO" \
    --token "$TOKEN" \
    --name "$RUNNER_NAME" \
    --labels "$LABELS" \
    --work "$RUNNER_DIR/_work" \
    --replace

echo "==> installing launchd service"
./svc.sh install
./svc.sh start
./svc.sh status || true

cat <<EOF

Runner '$RUNNER_NAME' should be online now:
  https://github.com/$REPO/settings/actions/runners

Then point the workflows at it:
  gh variable set MACOS_RUNNER --body "self-hosted" -R $REPO
  gh variable set XCODE_VERSION --body "$(xcodebuild -version | head -1 | awk '{print $2}')" -R $REPO
EOF

#!/bin/bash
set -e

usage() {
    cat <<'USAGE'
Builds this copy of logi-charge-status for Apple silicon and Intel, as releases are, and runs it,
quitting any copy that's already running.

  ./bin/run.sh          build and run
  ./bin/run.sh --log    then stream what it does (Ctrl-C stops the log, not the app)
USAGE
}

LOG=false
for arg in "$@"; do
    case $arg in
        --log) LOG=true ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg"; usage; exit 1 ;;
    esac
done

cd "$(dirname "$0")/.."

if ! xcrun --find swift > /dev/null 2>&1; then
    echo "Building logi-charge-status needs Xcode. Install it from the App Store, then run:"
    echo "  sudo xcode-select -s /Applications/Xcode.app"
    exit 1
fi

# Both architectures, as releases are built, so a local build matches what users get.
make run BUILD_FLAGS="--arch arm64 --arch x86_64"
echo "logi-charge-status is running from build/logi-charge-status.app. Look for it in the menu bar."

if [ "$LOG" = true ]; then
    make log
fi

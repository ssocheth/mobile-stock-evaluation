#!/usr/bin/env bash
# Stock Agent — one-time macOS setup.
#
# This script:
#   1. Verifies / installs Flutter via Homebrew
#   2. Checks for an Android emulator and prints instructions if none exists
#   3. Populates the Android skeleton with `flutter create`
#   4. Runs `flutter pub get` to fetch dependencies
#   5. Scaffolds backend/.env from .env.example if missing
#   6. Runs `npm install` for the backend
#
# Run from the project root:   ./setup.sh

set -e

CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

say()  { echo -e "${CYAN}==>${NC} ${BOLD}$1${NC}"; }
ok()   { echo -e "${GREEN}✓${NC} $1"; }
warn() { echo -e "${YELLOW}!${NC} $1"; }
err()  { echo -e "${RED}✗${NC} $1"; }

if [[ "$OSTYPE" != "darwin"* ]]; then
  err "This script is for macOS. On Linux/Windows install Flutter manually: https://docs.flutter.dev/get-started/install"
  exit 1
fi

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

# ------------------------------------------------------------------
say "1/6  Checking Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  warn "Homebrew not found. Install from https://brew.sh and re-run this script."
  exit 1
fi
ok "Homebrew found"

# ------------------------------------------------------------------
say "2/6  Checking Flutter"
if ! command -v flutter >/dev/null 2>&1; then
  warn "Flutter not installed. Installing via Homebrew (this can take a few minutes)…"
  brew install --cask flutter
fi
flutter --version | head -1
ok "Flutter ready"

# ------------------------------------------------------------------
say "3/6  Running flutter doctor (quick check)"
flutter doctor || true
echo
warn "If 'Android toolchain' or 'Android Studio' shows a red ✗, install Android Studio:"
echo "      → https://developer.android.com/studio"
echo "      Then open Android Studio → Tools → Device Manager → Create Virtual Device."
echo "      A Pixel 7 with API 34 is a safe default."
echo

# ------------------------------------------------------------------
say "4/6  Populating Android (and iOS) skeleton"
# `flutter create` is non-destructive: it fills missing platform files but
# does not overwrite our custom code in lib/ or android/app/.
flutter create --platforms=android,ios --org com.stockagent --project-name stock_agent . >/dev/null
ok "Android + iOS scaffold populated"

# ------------------------------------------------------------------
say "5/6  Fetching Flutter dependencies"
flutter pub get
ok "pub get complete"

# ------------------------------------------------------------------
say "6/6  Backend setup"
if [ ! -f backend/.env ]; then
  cp backend/.env.example backend/.env
  warn "Created backend/.env from the template."
  warn "Open it and add your keys before starting the backend:"
  echo "      ANTHROPIC_API_KEY  -> https://console.anthropic.com/"
  echo "      ALPHA_VANTAGE_KEY  -> https://www.alphavantage.co/support/#api-key"
  echo "      FINNHUB_KEY        -> https://finnhub.io/dashboard"
else
  ok "backend/.env already present"
fi

if command -v node >/dev/null 2>&1; then
  pushd backend >/dev/null
  npm install --silent
  popd >/dev/null
  ok "Backend dependencies installed"
else
  warn "Node.js is not installed. Install it with: brew install node"
fi

echo
echo -e "${GREEN}${BOLD}Setup complete.${NC}"
echo
echo "Next steps:"
echo "  1. Edit ${BOLD}backend/.env${NC} with your API keys."
echo "  2. Start an Android emulator from Android Studio → Device Manager."
echo "  3. Run: ${BOLD}./run.sh${NC}"
echo
echo "The run script will start the backend and launch the app on your emulator."

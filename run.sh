#!/usr/bin/env bash
# Stock Agent — start the backend, boot an emulator, run the app.
#
# Usage:  ./run.sh
#
# Assumes ./setup.sh has been run successfully.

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

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

# ------------------------------------------------------------------
say "Checking prerequisites"
for cmd in flutter node; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "$cmd is not installed. Run ./setup.sh first."
    exit 1
  fi
done
if [ ! -f backend/.env ]; then
  err "backend/.env missing. Run ./setup.sh and edit backend/.env with your keys."
  exit 1
fi
if ! grep -q '^ANTHROPIC_API_KEY=sk-ant-' backend/.env; then
  warn "ANTHROPIC_API_KEY does not look set in backend/.env. The /analyze endpoint will fail until you add a real key."
fi
ok "Prereqs OK"

# ------------------------------------------------------------------
say "Starting backend"
mkdir -p .logs
( cd backend && nohup node server.js >../.logs/backend.log 2>&1 & echo $! >../.logs/backend.pid )
sleep 1
BACKEND_PID=$(cat .logs/backend.pid)
if kill -0 "$BACKEND_PID" 2>/dev/null; then
  ok "Backend started (pid $BACKEND_PID, log at .logs/backend.log)"
else
  err "Backend failed to start. Tail with: tail -f .logs/backend.log"
  exit 1
fi

# Quick health check
sleep 1
if curl -s -f http://localhost:8787/health >/dev/null; then
  ok "Backend health check passed (http://localhost:8787/health)"
else
  warn "Backend not responding to /health yet — may still be booting."
fi

# ------------------------------------------------------------------
say "Looking for an Android emulator"
RUNNING_DEVICE=$(flutter devices --machine 2>/dev/null | grep -o '"id":"emulator-[0-9]*"' | head -1 | cut -d'"' -f4)
if [ -z "$RUNNING_DEVICE" ]; then
  AVAILABLE_EMU=$(flutter emulators 2>/dev/null | awk '/^[A-Za-z0-9_]+ /{print $1; exit}')
  if [ -n "$AVAILABLE_EMU" ]; then
    say "Booting emulator: $AVAILABLE_EMU"
    flutter emulators --launch "$AVAILABLE_EMU" >/dev/null 2>&1 &
    echo "  Waiting for emulator to come online…"
    for i in $(seq 1 60); do
      sleep 2
      RUNNING_DEVICE=$(flutter devices --machine 2>/dev/null | grep -o '"id":"emulator-[0-9]*"' | head -1 | cut -d'"' -f4)
      [ -n "$RUNNING_DEVICE" ] && break
      printf "."
    done
    echo
  fi
fi

if [ -z "$RUNNING_DEVICE" ]; then
  err "No emulator is running and none could be booted automatically."
  echo "      Open Android Studio → Tools → Device Manager → start an emulator,"
  echo "      then re-run ./run.sh"
  echo
  warn "Stopping backend (pid $BACKEND_PID)"
  kill "$BACKEND_PID" 2>/dev/null || true
  exit 1
fi
ok "Emulator online: $RUNNING_DEVICE"

# ------------------------------------------------------------------
say "Running app on $RUNNING_DEVICE"
echo "      Hot reload: r   |   Hot restart: R   |   Quit: q"
echo
trap 'echo; warn "Stopping backend (pid $BACKEND_PID)"; kill "$BACKEND_PID" 2>/dev/null || true' EXIT

flutter run -d "$RUNNING_DEVICE"

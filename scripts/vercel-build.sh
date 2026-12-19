#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(pwd)"
FLUTTER_DIR="/tmp/flutter"

if ! command -v flutter >/dev/null 2>&1; then
  if [ ! -d "$FLUTTER_DIR" ]; then
    echo "Installing Flutter SDK (stable)..."
    git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$FLUTTER_DIR"
  fi
  export PATH="$FLUTTER_DIR/bin:$PATH"
fi

git config --global --add safe.directory "$FLUTTER_DIR" || true
flutter config --no-analytics
flutter --version

cd "$ROOT_DIR/vayu_flutter"

# pubspec.yaml lists .env as an asset for local mobile builds.
# Create an empty stub on Vercel so no private keys are ever bundled into build/web.
if [ ! -f ".env" ]; then
  touch .env
fi

flutter pub get

flutter build web --release \
  --no-wasm-dry-run \
  --dart-define="SUPABASE_URL=${SUPABASE_URL:-}" \
  --dart-define="SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY:-}" \
  --dart-define="USE_CHAT_PROXY=${USE_CHAT_PROXY:-false}" \
  --dart-define="USE_VERCEL_PROXY=${USE_VERCEL_PROXY:-true}"

#!/usr/bin/env bash
set -euo pipefail

# Prevent git dubious-ownership errors inside Vercel's root build container
git config --global --add safe.directory '*' || true

FLUTTER_DIR="${PWD}/flutter-sdk"

# Reuse cached Flutter SDK across Vercel builds instead of failing on existing folder
if [ -d "${FLUTTER_DIR}/.git" ]; then
  echo "[FASTER Vercel] Reusing cached Flutter SDK..."
  git -C "${FLUTTER_DIR}" fetch --depth 1 origin stable || true
  git -C "${FLUTTER_DIR}" reset --hard origin/stable || true
else
  rm -rf "${FLUTTER_DIR}"
  echo "[FASTER Vercel] Cloning Flutter stable SDK..."
  git clone https://github.com/flutter/flutter.git --depth 1 -b stable "${FLUTTER_DIR}"
fi

export PATH="${FLUTTER_DIR}/bin:${FLUTTER_DIR}/bin/cache/dart-sdk/bin:${PATH}"
export PUB_CACHE="${PWD}/.pub-cache"

echo "[FASTER Vercel] Flutter version:"
flutter --version --suppress-analytics

flutter config --no-analytics --enable-web
flutter pub get
flutter build web --release --no-wasm-dry-run --pwa-strategy=none

#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

ENV_FILE="${1:-.env.local}"
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: ${ENV_FILE} not found." >&2
  exit 1
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: flutter CLI not found." >&2
  exit 1
fi

BUILD_MODE="${2:-release}"
echo "==> Building Android APK (${BUILD_MODE}) with ${ENV_FILE}"
(cd app && flutter build apk "--${BUILD_MODE}" --no-pub --dart-define-from-file="../${ENV_FILE}")

echo "APK output available under app/build/app/outputs/flutter-apk/"

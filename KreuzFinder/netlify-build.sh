#!/usr/bin/env bash
set -euo pipefail

: "${SUPABASE_URL:?Set SUPABASE_URL in Netlify environment variables}"
: "${SUPABASE_PUBLISHABLE_KEY:?Set SUPABASE_PUBLISHABLE_KEY in Netlify environment variables}"
: "${KREUZFINDER_BASE_URL:?Set KREUZFINDER_BASE_URL in Netlify environment variables}"

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.3}"
CACHE_DIR="${NETLIFY_CACHE_DIR:-${HOME}/.cache}"
FLUTTER_ROOT="${CACHE_DIR}/flutter-${FLUTTER_VERSION}"

if [[ ! -x "${FLUTTER_ROOT}/bin/flutter" ]]; then
    mkdir -p "${CACHE_DIR}"
    INSTALL_DIR="$(mktemp -d "${CACHE_DIR}/flutter-install.XXXXXX")"
    trap 'rm -rf "${INSTALL_DIR}"' EXIT
    ARCHIVE="${INSTALL_DIR}/flutter.tar.xz"

    curl --fail --location --silent --show-error \
        "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
        --output "${ARCHIVE}"
    tar -xJf "${ARCHIVE}" -C "${INSTALL_DIR}"
    mv "${INSTALL_DIR}/flutter" "${FLUTTER_ROOT}"
fi

export PATH="${FLUTTER_ROOT}/bin:${PATH}"
flutter config --no-analytics
flutter build web --release --no-wasm-dry-run \
    "--dart-define=SUPABASE_URL=${SUPABASE_URL}" \
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=${SUPABASE_PUBLISHABLE_KEY}" \
    "--dart-define=KREUZFINDER_BASE_URL=${KREUZFINDER_BASE_URL}"

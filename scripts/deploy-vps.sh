#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${APP_DIR:-/var/www/sisgerp}"
REPO_URL="${REPO_URL:-https://github.com/rayhenrique/sisgerpnew.git}"
KEEP_RELEASES="${KEEP_RELEASES:-5}"
SERVICE_NAME="${SERVICE_NAME:-sisgerp}"

if (( $# != 0 )); then
  echo "Uso: bash scripts/deploy-vps.sh" >&2
  exit 1
fi

mkdir -p "${APP_DIR}/repo" "${APP_DIR}/releases"

if [ ! -d "${APP_DIR}/repo/.git" ]; then
  git clone "${REPO_URL}" "${APP_DIR}/repo"
fi

cd "${APP_DIR}/repo"
git switch main
git pull --ff-only origin main
if [[ "$(git rev-parse HEAD)" != "$(git rev-parse FETCH_HEAD)" ]]; then
  echo "A main local deve corresponder à main remota antes do deploy." >&2
  exit 1
fi

export NODE_ENV=production
export NEXT_TELEMETRY_DISABLED=1

npm ci --include=dev
npm run build

VERSION="$(node -p 'require("./package.json").version')"
RELEASE_ID="$(date +%Y%m%d%H%M%S)-${VERSION}"
RELEASE_DIR="${APP_DIR}/releases/${RELEASE_ID}"
mkdir -p "${RELEASE_DIR}"

cp -R .next/standalone/* "${RELEASE_DIR}/"
mkdir -p "${RELEASE_DIR}/.next"
cp -R .next/static "${RELEASE_DIR}/.next/static"
cp -R public "${RELEASE_DIR}/public"

ln -sfn "${RELEASE_DIR}" "${APP_DIR}/current"

systemctl daemon-reload
systemctl restart "${SERVICE_NAME}"

ls -1dt "${APP_DIR}/releases/"* | tail -n +"$((KEEP_RELEASES + 1))" | xargs -r rm -rf

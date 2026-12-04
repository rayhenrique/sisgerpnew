#!/usr/bin/env bash
set -euo pipefail

APP_DIR="${APP_DIR:-/var/www/sisgerp}"
REPO_URL="${REPO_URL:-https://github.com/rayhenrique/sisgerpnew.git}"
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-rayhenrique/sisgerpnew}"
KEEP_RELEASES="${KEEP_RELEASES:-5}"
SERVICE_NAME="${SERVICE_NAME:-sisgerp}"
TAG="${1:-}"

if [[ ! "$TAG" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  echo "Uso: bash scripts/deploy-vps.sh v<major>.<minor>.<patch>" >&2
  exit 1
fi

if [[ "$(gh release view "$TAG" --repo "$GITHUB_REPOSITORY" --json isDraft,isPrerelease --jq '.isDraft or .isPrerelease')" != false ]]; then
  echo "A tag $TAG precisa ter uma GitHub Release estável publicada." >&2
  exit 1
fi
PUBLISHED_SHA="$(gh api "repos/$GITHUB_REPOSITORY/commits/$TAG" --jq '.sha')"

mkdir -p "${APP_DIR}/repo" "${APP_DIR}/releases"

if [ ! -d "${APP_DIR}/repo/.git" ]; then
  git clone "${REPO_URL}" "${APP_DIR}/repo"
fi

cd "${APP_DIR}/repo"
git fetch --no-tags origin "refs/tags/$TAG"
if [[ "$(git rev-parse 'FETCH_HEAD^{commit}')" != "$PUBLISHED_SHA" ]]; then
  echo "O commit da tag diverge da release publicada." >&2
  exit 1
fi
git checkout --detach "$PUBLISHED_SHA"
if [[ "$(node -p 'require("./package.json").version')" != "${TAG#v}" ]]; then
  echo "A versão do package.json diverge da tag $TAG." >&2
  exit 1
fi

export NODE_ENV=production
export NEXT_TELEMETRY_DISABLED=1

npm ci --include=dev
npm run releases:check
npm run build

RELEASE_ID="$(date +%Y%m%d%H%M%S)-${TAG}"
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

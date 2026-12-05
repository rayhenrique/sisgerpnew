#!/usr/bin/env bash
set -euo pipefail
if (( EUID == 0 )); then printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; fi
source "$(dirname -- "$0")/vps-common.sh"

(( $# == 0 )) || die "uso: bash scripts/status-vps.sh"
instance_config
instance_lock shared
active=$(pointer current)
prior=$(pointer previous)
printf 'Domínio: %s\nServiço: %s\nArtefato ativo: %s\nAnterior: %s\n' \
  "$DOMAIN" "$SERVICE_NAME" "${active:-nenhum}" "${prior:-nenhum}"
if [[ -n "$active" ]]; then
  mapfile -t meta <"$APP_DIR/releases/$active/release.meta"
  printf 'Versão: %s\nSHA: %s\n' "${meta[0]}" "${meta[1]}"
fi
ok=0
if artifact_healthy "$active"; then
  printf 'Healthcheck: saudável\n'
else
  printf 'Healthcheck: indisponível\n'
  ok=1
fi
printf 'Artefatos disponíveis:\n'
while IFS= read -r id; do printf '  %s\n' "$id"; done < <(release_ids)
exit "$ok"

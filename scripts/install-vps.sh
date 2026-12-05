#!/usr/bin/env bash
set -euo pipefail
if (( EUID == 0 )); then printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; fi
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
source "$script_dir/vps-common.sh"

(( $# == 0 )) || die "uso: bash scripts/install-vps.sh"
instance_config
if [[ ! -e "$APP_DIR" ]]; then mkdir -m 700 -p -- "$APP_DIR"; fi
managed_dir "$APP_DIR"
for directory in "$APP_DIR"/{shared,releases,logs}; do
  if [[ ! -e "$directory" && ! -L "$directory" ]]; then mkdir -m 700 -- "$directory"; fi
  managed_dir "$directory"
done
instance_lock
check_resources
check_port
clone_or_check_repo

if [[ ! -e "$ENV_FILE" && ! -L "$ENV_FILE" ]]; then
  mkdir -p -- "$(dirname -- "$ENV_FILE")"
  (set -o noclobber; cat -- "$script_dir/../deploy/sisgerp.env.template" >"$ENV_FILE") ||
    die "não foi possível criar o modelo de ambiente."
fi
check_environment

unit="$APP_DIR/shared/$SERVICE_NAME"
[[ ! -L "$unit" && ( ! -e "$unit" || ( -f "$unit" && -O "$unit" ) ) ]] || die "candidato de unit inválido."
render_unit() {
  sed -e "s|@APP_USER@|$APP_USER|g" -e "s|@APP_GROUP@|$APP_GROUP|g" \
    -e "s|@APP_DIR@|$APP_DIR|g" -e "s|@ENV_FILE@|$ENV_FILE|g" \
    -e "s|@PORT@|$PORT|g" "$script_dir/../deploy/sisgerp.service"
}
if [[ -e "$unit" ]]; then
  render_unit | cmp -s - "$unit" || die "unit candidata existente diverge. Revise $unit manualmente."
else
  (set -o noclobber; render_unit >"$unit") || die "não foi possível gerar a unit candidata."
fi
log "Estrutura preparada para $DOMAIN. Candidato de unit: $unit."
printf '%s\n' "Preencha o ambiente e siga a etapa administrativa antes do primeiro deploy."

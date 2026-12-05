#!/usr/bin/env bash
set -euo pipefail
if (( EUID == 0 )); then printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; fi
source "$(dirname -- "$0")/vps-common.sh"

(( $# == 1 || $# == 2 )) || die "uso: bash scripts/rollback-vps.sh previous|ID [--db-compatible]"
[[ $# == 1 || "$2" == --db-compatible ]] || die "opção inválida."
instance_config
instance_lock
check_environment
check_service
target="$1"
if [[ "$target" == previous ]]; then target=$(pointer previous); fi
valid_release "$target" || die "artefato de rollback inválido ou indisponível."

if [[ "${2:-}" != --db-compatible ]]; then
  [[ -t 0 ]] || die "confirme previamente a compatibilidade com o banco e use --db-compatible."
  printf 'O artefato e o banco atual são compatíveis? Digite SIM para continuar: ' >&2
  read -r answer
  [[ "$answer" == SIM ]] || die "rollback cancelado."
fi
log "Rollback solicitado para $target."
activate "$target"

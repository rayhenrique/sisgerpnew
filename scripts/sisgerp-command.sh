#!/usr/bin/env bash
set -euo pipefail
(( EUID != 0 )) || { printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; }
script_dir=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
source "$script_dir/vps-common.sh"

case "${0##*/}" in
  sisgerp-update)
    (( $# == 0 )) || die "uso: sisgerp-update"
    exec bash "$script_dir/deploy-vps.sh" --refresh-commands ;;
  sisgerp-status)
    exec bash "$script_dir/status-vps.sh" "$@" ;;
  sisgerp-rollback)
    (( $# <= 1 )) || die "uso: sisgerp-rollback [previous|ID]"
    # A compatibilidade do alvo é confirmada no script de rollback.
    exec env -u SISGERP_RECOVER_RELEASE bash "$script_dir/rollback-vps.sh" "${1:-previous}" ;;
  sisgerp-logs)
    instance_config
    case "${1:-}" in
      ''|--follow)
        (( $# <= 1 )) || die "uso: sisgerp-logs [--follow|--service]"
        managed_dir "$APP_DIR/logs"
        file="$APP_DIR/logs/operations.log"
        [[ -f "$file" && ! -L "$file" && -O "$file" ]] || die "log operacional indisponível."
        if [[ "${1:-}" == --follow ]]; then exec tail -n 100 -f -- "$file"; fi
        exec tail -n 100 -- "$file" ;;
      --service)
        (( $# == 1 )) || die "uso: sisgerp-logs [--follow|--service]"
        exec journalctl --unit="$SERVICE_NAME" --lines=100 --no-pager ;;
      *) die "uso: sisgerp-logs [--service]" ;;
    esac ;;
  sisgerp-restart)
    (( $# == 0 )) || die "uso: sisgerp-restart"
    instance_config
    instance_lock exclusive
    check_environment
    check_port
    check_service
    active=$(pointer current)
    [[ -n "$active" ]] || die "nenhum artefato ativo."
    restart_healthy "$active" || die "reinício sem healthcheck válido."
    log "Artefato ativo reiniciado e saudável: $active." ;;
  *) die "execute um dos comandos instalados do SISGERP." ;;
esac

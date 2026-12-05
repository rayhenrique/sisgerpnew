#!/usr/bin/env bash
set -euo pipefail
(( EUID != 0 )) || { echo 'Execute setup-instance.sh como o usuário dedicado.' >&2; exit 1; }
[[ -t 0 ]] || { echo 'Use um terminal interativo.' >&2; exit 1; }
script_dir=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
source "$script_dir/vps-common.sh"
(( $# <= 1 )) || die "uso: bash scripts/setup-instance.sh [--dry-run|--deploy]"
case "${1:-}" in ''|--dry-run|--deploy) ;; *) die "opção inválida." ;; esac
action=${1:-}
umask 077

prompt() {
  local message="$1" fallback="${2:-}" value
  printf '%s%s: ' "$message" "${fallback:+ [$fallback]}" >&2
  read -r value || die "entrada interrompida."
  printf '%s' "${value:-$fallback}"
}

secret() {
  local value
  printf '%s: ' "$1" >&2
  read -rs value || die "entrada interrompida."
  printf '\n' >&2
  [[ "$value" =~ ^[A-Za-z0-9_.-]+$ ]] || die "chave ausente ou com formato inválido."
  printf '%s' "$value"
}

write_new() {
  local target="$1" temp
  temp=$(mktemp "$(dirname -- "$target")/.sisgerp.XXXXXXXX")
  if ! cat >"$temp" || ! ln -T -- "$temp" "$target"; then
    rm -f -- "$temp"
    die "arquivo já existe ou não pôde ser criado: $target."
  fi
  rm -f -- "$temp"
}

mkdir_private() {
  local dir="$1"
  safe_path "$dir" || die "diretório inseguro: $dir."
  [[ -e "$dir" || -L "$dir" ]] || mkdir -m 700 -- "$dir"
  managed_dir "$dir"
  local mode
  mode=$(stat -c %a -- "$dir")
  (( (8#$mode & 022) == 0 )) || die "diretório gravável por terceiros: $dir."
}

export SISGERP_CONFIG="${SISGERP_CONFIG:-$HOME/.config/sisgerp/instance.conf}"
safe_path "$SISGERP_CONFIG" && [[ "$SISGERP_CONFIG" == "$HOME/.config/sisgerp/"* ]] ||
  die "use um instance.conf dentro de ~/.config/sisgerp/."
safe_path "$HOME" || die "HOME inválido."
for bin in git node npm curl flock df awk ss tar systemctl sudo; do
  command -v "$bin" >/dev/null || die "dependência ausente: $bin."
done
[[ "$(node -p 'process.versions.node.split(".")[0]')" == 22 ]] || die "use Node.js 22."
APP_DIR=$HOME
check_resources

existing=no
if [[ -e "$SISGERP_CONFIG" || -L "$SISGERP_CONFIG" ]]; then
  instance_config
  existing=yes
  [[ "$SERVICE_NAME" == sisgerp-*.service && "$APP_DIR" == "$HOME/.local/share/sisgerp/"* ]] ||
    die "instalação existente fora deste layout. Use o guia de adoção."
  instance_id=${SERVICE_NAME#sisgerp-}
  instance_id=${instance_id%.service}
else
  [[ "$action" != --deploy ]] || die "prepare primeiro a instância."
  instance_id=$(prompt 'Identificador do município')
  APP_USER=$(prompt 'Usuário Linux dedicado' "$(id -un)")
  APP_GROUP=$(prompt 'Grupo Linux primário' "$(id -gn)")
  shopt -s nullglob
  sites=("$HOME"/htdocs/*/)
  site_default=
  if (( ${#sites[@]} == 1 )); then site_default=$(basename -- "${sites[0]}"); fi
  DOMAIN=$(prompt 'Domínio CloudPanel' "$site_default")
  PORT=$(prompt 'Porta interna loopback' 3100)
  KEEP_RELEASES=$(prompt 'Quantidade de releases' 5)
  detected_repo=$(git -C "$script_dir" remote get-url origin 2>/dev/null || true)
  REPO_URL=$(prompt 'Remoto Git' "$detected_repo")
  APP_DIR="$HOME/.local/share/sisgerp/$instance_id"
  PUBLIC_ROOT="$HOME/htdocs/$DOMAIN"
  SERVICE_NAME="sisgerp-$instance_id.service"
  ENV_FILE="$APP_DIR/shared/.env.local"
fi

[[ "$instance_id" =~ ^[a-z0-9][a-z0-9-]{0,31}$ &&
  "$APP_USER" =~ ^[a-z_][a-z0-9_-]*$ && "$APP_GROUP" =~ ^[a-z_][a-z0-9_-]*$ &&
  "$APP_USER" == "$(id -un)" && "$APP_GROUP" == "$(id -gn)" ]] || die "instância, usuário ou grupo inválido."
[[ "$DOMAIN" =~ ^[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*$ && "$DOMAIN" != *..* ]] || die "domínio inválido."
[[ "$PORT" =~ ^[1-9][0-9]{3,4}$ ]] && (( PORT >= 1024 && PORT <= 65535 )) || die "porta inválida."
[[ "$KEEP_RELEASES" =~ ^[1-9][0-9]?$ ]] && (( KEEP_RELEASES >= 2 )) || die "retenção inválida."
[[ "$REPO_URL" =~ ^(https://[^/@[:space:]]+/[^[:space:]?#]+|git@[^:[:space:]]+:[^[:space:]]+)$ ]] ||
  die "use HTTPS sem credenciais ou SSH."
[[ "$APP_DIR" == "$HOME/.local/share/sisgerp/$instance_id" &&
  "$PUBLIC_ROOT" == "$HOME/htdocs/$DOMAIN" && "$ENV_FILE" == "$APP_DIR/shared/.env.local" ]] ||
  die "a configuração existente diverge deste layout."
safe_path "$APP_DIR" && safe_path "$PUBLIC_ROOT" || die "caminho inválido."
[[ -d "$PUBLIC_ROOT" && ! -L "$PUBLIC_ROOT" && -O "$PUBLIC_ROOT" ]] || die "crie o site Node.js no CloudPanel primeiro."
check_port

printf 'Instância: %s | %s | %s:%s | %s\nAmbiente privado: %s\n' \
  "$instance_id" "$DOMAIN" 127.0.0.1 "$PORT" "$SERVICE_NAME" "$ENV_FILE"
printf 'Etapa administrativa independente: setup-instance-admin.sh %q %q %q %q %q\n' \
  "$instance_id" "$DOMAIN" "$APP_USER" "$APP_GROUP" "$PORT"
if [[ "$action" == --dry-run ]]; then
  printf '%s\n' 'Dry-run: nenhuma alteração realizada.'
  exit
fi

if [[ "$action" == --deploy ]]; then
  check_environment
  check_service
  project=$(supabase_project "$ENV_FILE") || die "URL Supabase inválida."
  printf 'Projeto Supabase do ambiente: %s. Confirme a inicialização conforme o guia.\n' "$project"
  [[ "$(prompt "Digite SUPABASE INICIALIZADO $project")" == "SUPABASE INICIALIZADO $project" ]] ||
    die "inicialização do projeto não confirmada."
  bash "$script_dir/install-vps-commands.sh"
  "$HOME/.local/bin/sisgerp-update"
  "$HOME/.local/bin/sisgerp-status"
  printf 'Valide https://%s no CloudPanel e no navegador.\n' "$DOMAIN"
  exit
fi

[[ "$(prompt "Digite PREPARAR $instance_id")" == "PREPARAR $instance_id" ]] || die "preparação cancelada."
if [[ ! -e "$ENV_FILE" && ! -L "$ENV_FILE" ]]; then
  url=$(prompt 'URL HTTPS do projeto Supabase')
  [[ "$url" =~ ^https://[a-z0-9-]+\.supabase\.co/?$ ]] || die "URL inválida para projeto Supabase hospedado."
  anon=$(secret 'Chave pública Supabase (anon)')
  service_key=$(secret 'Chave Supabase service_role')
  [[ "$anon" != "$service_key" ]] || die "as chaves devem ser distintas."
  gestor=$(prompt 'Habilitar Painel do Gestor (true/false)' false)
  backup=$(prompt 'Habilitar backup (somente após aprovação de segurança; true/false)' false)
  [[ "$gestor" =~ ^(true|false)$ && "$backup" =~ ^(true|false)$ ]] || die "flags inválidas."
  cron=$(node -e 'process.stdout.write(require("node:crypto").randomBytes(32).toString("hex"))')
fi

for dir in "$HOME/.config" "$HOME/.config/sisgerp" "$HOME/.local" "$HOME/.local/share" \
  "$HOME/.local/share/sisgerp" "$APP_DIR" "$APP_DIR/shared"; do
  mkdir_private "$dir"
done
[[ -d "$(dirname -- "$SISGERP_CONFIG")" ]] || die "diretório de configuração inexistente."
if [[ "$existing" == no ]]; then
  {
    printf '%s=%q\n' DOMAIN "$DOMAIN" APP_DIR "$APP_DIR" PUBLIC_ROOT "$PUBLIC_ROOT" \
      APP_USER "$APP_USER" APP_GROUP "$APP_GROUP" SERVICE_NAME "$SERVICE_NAME" PORT "$PORT" \
      KEEP_RELEASES "$KEEP_RELEASES" REPO_URL "$REPO_URL" ENV_FILE "$ENV_FILE"
  } | write_new "$SISGERP_CONFIG"
fi

if [[ ! -e "$ENV_FILE" && ! -L "$ENV_FILE" ]]; then
  [[ -n "${url:-}" ]] || die "ambiente mudou durante a preparação; execute novamente."
  {
    printf 'NEXT_PUBLIC_SUPABASE_URL=%s\nNEXT_PUBLIC_SUPABASE_ANON_KEY=%s\nSUPABASE_SERVICE_ROLE_KEY=%s\n' "$url" "$anon" "$service_key"
    printf 'CRON_SECRET=%s\nENABLE_PAINEL_GESTOR=%s\nENABLE_BACKUP_MODULE=%s\n' "$cron" "$gestor" "$backup"
  } | write_new "$ENV_FILE"
fi
unset anon service_key cron
check_environment
bash "$script_dir/install-vps.sh"
bash "$script_dir/install-vps-commands.sh"
printf '%s\n' 'Preparação concluída. Instale a unit na etapa administrativa e retome com setup-instance.sh --deploy.'

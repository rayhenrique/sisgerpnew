#!/usr/bin/env bash

die() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

safe_path() {
  [[ "$1" =~ ^/[A-Za-z0-9_./-]+$ && "$1" != / && "$(realpath -m -- "$1")" == "$1" ]]
}

instance_config() {
  (( EUID != 0 )) || die "execute como o usuário da instância."
  umask 077
  local config="${SISGERP_CONFIG:-$HOME/.config/sisgerp/instance.conf}" owner mode command script
  [[ -f "$config" && ! -L "$config" ]] || die "configure SISGERP_CONFIG a partir do modelo."
  read -r owner mode < <(stat -c '%u %a' -- "$config")
  [[ "$owner" == "$EUID" && "$mode" == 600 ]] || die "a configuração deve pertencer ao usuário e ter modo 600."
  # Configuração Bash pertencente ao próprio operador.
  # shellcheck source=/dev/null
  source "$config"
  [[ "${APP_USER:-}" =~ ^[a-z_][a-z0-9_-]*$ && "${APP_GROUP:-}" =~ ^[a-z_][a-z0-9_-]*$ &&
    "$APP_USER" == "$(id -un)" && "$APP_GROUP" == "$(id -gn)" ]] ||
    die "o usuário e o grupo primário devem corresponder à configuração."
  [[ "${DOMAIN:-}" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] || die "DOMAIN inválido."
  [[ "${SERVICE_NAME:-}" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*\.service$ ]] || die "SERVICE_NAME inválido."
  [[ "${PORT:-}" =~ ^[1-9][0-9]{3,4}$ ]] && (( PORT >= 1024 && PORT <= 65535 )) || die "PORT inválida."
  [[ "${KEEP_RELEASES:-}" =~ ^[1-9][0-9]?$ ]] && (( KEEP_RELEASES >= 2 )) || die "retenção deve estar entre 2 e 99."
  [[ "${REPO_URL:-}" =~ ^(https://[^/@[:space:]]+/[^[:space:]?#]+|git@[^:[:space:]]+:[^[:space:]]+)$ ]] ||
    die "use uma URL Git HTTPS sem credenciais ou SSH."
  safe_path "${APP_DIR:-}" && safe_path "${PUBLIC_ROOT:-}" || die "caminho da instância ou do site inválido."
  [[ "$APP_DIR/" != "$PUBLIC_ROOT/"* && "$PUBLIC_ROOT/" != "$APP_DIR/"* ]] ||
    die "a instância e a área pública devem estar em árvores separadas."
  script=$(realpath -e -- "${BASH_SOURCE[1]}") || die "script de operação inválido."
  [[ "$script" != "$APP_DIR/repo/"* ]] || die "execute os scripts de uma cópia fora do checkout gerenciado."
  ENV_FILE="${ENV_FILE:-$APP_DIR/shared/.env.local}"
  safe_path "$ENV_FILE" && [[ "$ENV_FILE" == "$APP_DIR/shared/"* ]] || die "use um arquivo de ambiente dentro de shared/."
  for command in git node npm curl flock df awk ss tar systemctl sudo; do
    command -v "$command" >/dev/null || die "dependência ausente: $command."
  done
  [[ "$(node -p 'process.versions.node.split(".")[0]')" == 22 ]] || die "use Node.js 22."
}

managed_dir() {
  [[ -d "$1" && ! -L "$1" && -O "$1" && -w "$1" ]] || die "diretório inválido ou sem acesso: $1."
}

check_login_profile() {
  local candidate mode guidance
  managed_dir "$HOME"
  mode=$(stat -c %a -- "$HOME")
  (( (8#$mode & 022) == 0 )) || die 'HOME gravável por terceiros. Como proprietário, execute chmod go-w -- "$HOME".'
  # O Bash lê somente o primeiro arquivo de login disponível nesta ordem.
  login_profile="$HOME/.profile"
  for candidate in "$HOME/.bash_profile" "$HOME/.bash_login" "$login_profile"; do
    if [[ -e "$candidate" || -L "$candidate" ]]; then
      login_profile="$candidate"
      break
    fi
  done
  if [[ -e "$login_profile" || -L "$login_profile" ]]; then
    [[ -f "$login_profile" && ! -L "$login_profile" && -O "$login_profile" &&
      -r "$login_profile" && -w "$login_profile" ]] ||
      die "arquivo de login inseguro ou sem acesso: $login_profile."
    mode=$(stat -c %a -- "$login_profile")
    printf -v guidance "%q" "$login_profile"
    (( (8#$mode & 022) == 0 )) || die "arquivo de login gravável por terceiros: $login_profile. Como proprietário, execute chmod go-w -- $guidance."
  fi
}

instance_lock() {
  local mode="${1:-exclusive}" lock="$APP_DIR/shared/operations.lock" directory
  for directory in "$APP_DIR" "$APP_DIR"/{shared,releases,logs}; do managed_dir "$directory"; done
  [[ "$(stat -c %a -- "$APP_DIR")" == 700 ]] || die "o diretório da instância deve ter modo 700."
  [[ ! -L "$lock" && ( ! -e "$lock" || ( -f "$lock" && -O "$lock" ) ) ]] || die "arquivo de lock inválido."
  exec 9>>"$lock"
  if [[ "$mode" == shared ]]; then
    flock -sn 9 || die "há uma operação em andamento."
  else
    flock -xn 9 || die "há uma operação em andamento."
  fi
}

log() {
  local file="$APP_DIR/logs/operations.log" message
  message="$(date -u +%FT%TZ) $*"
  [[ ! -L "$file" && ( ! -e "$file" || ( -f "$file" && -O "$file" ) ) ]] || die "arquivo de log inválido."
  printf '%s\n' "$message" >>"$file"
  printf '%s\n' "$message" >&2
}

check_environment() {
  local owner mode
  [[ -f "$ENV_FILE" && ! -L "$ENV_FILE" ]] || die "preencha o arquivo de ambiente."
  read -r owner mode < <(stat -c '%u %a' -- "$ENV_FILE")
  [[ "$owner" == "$EUID" && "$mode" == 600 ]] || die "o arquivo de ambiente deve pertencer ao usuário e ter modo 600."
}

check_resources() {
  df -Pk -- "$APP_DIR" | awk 'END { exit !($4 >= 3145728) }' || die "reserve ao menos 3 GiB de disco."
  awk '/^(MemAvailable|SwapFree):/ { total += $2 } END { exit !(total >= 1572864) }' /proc/meminfo ||
    die "disponibilize ao menos 1,5 GiB entre memória e swap."
}

check_port() {
  local listeners pid
  listeners=$(ss -H -ltnp "sport = :$PORT") || die "não foi possível verificar a porta."
  if [[ -n "$listeners" ]]; then
    pid=$(main_pid) && listener_matches "$listeners" "$pid" || die "a porta $PORT pertence a outro processo."
  fi
}

check_service() {
  local unit
  unit=$(systemctl show --all -p LoadState -p User -p Group -p WorkingDirectory -p EnvironmentFiles "$SERVICE_NAME") ||
    die "não foi possível consultar a unit configurada."
  unit=$'\n'"$unit"$'\n'
  [[ "$unit" == *$'\nLoadState=loaded\n'* && "$unit" == *$'\n'"User=$APP_USER"$'\n'* &&
    "$unit" == *$'\n'"Group=$APP_GROUP"$'\n'* &&
    "$unit" == *$'\n'"WorkingDirectory=$APP_DIR/current"$'\n'* ]] ||
    die "a unit deve usar o usuário, o grupo e o diretório current desta instância."
  if [[ "$unit" == *$'\nEnvironmentFiles='* && "$unit" != *$'\nEnvironmentFiles=\n'* ]]; then
    die "remova EnvironmentFile da unit para o ambiente ser lido pelo usuário da instância."
  fi
  sudo -n -l /usr/bin/systemctl restart "$SERVICE_NAME" >/dev/null 2>&1 ||
    die "configure autorização de reinício exclusiva para $SERVICE_NAME."
}

clone_or_check_repo() {
  local repo="$APP_DIR/repo"
  if [[ ! -e "$repo" && ! -L "$repo" ]]; then
    git clone --branch main --single-branch --no-tags -- "$REPO_URL" "$repo" >/dev/null 2>&1 ||
      die "falha ao clonar main. Confira o acesso Git."
  fi
  managed_dir "$repo"
  [[ -d "$repo/.git" && ! -L "$repo/.git" && "$(git -C "$repo" remote get-url origin)" == "$REPO_URL" ]] ||
    die "repo/ existente com remoto ou estrutura divergente."
}

update_repo() {
  local repo="$APP_DIR/repo" dirty head remote
  dirty=$(git -C "$repo" status --porcelain=v1 --untracked-files=all) || die "não foi possível verificar repo/."
  [[ -z "$dirty" ]] || die "repo/ tem alterações locais."
  [[ "$(git -C "$repo" symbolic-ref --short HEAD)" == main ]] || die "repo/ deve estar na main."
  git -C "$repo" pull --ff-only --no-tags origin main >/dev/null 2>&1 || die "main divergente ou falha no git pull."
  head=$(git -C "$repo" rev-parse HEAD) || die "HEAD inválido."
  remote=$(git -C "$repo" rev-parse refs/remotes/origin/main) || die "origin/main inexistente."
  [[ "$head" == "$remote" && "$head" =~ ^[0-9a-f]{40}$ ]] || die "HEAD diverge de origin/main."
  SHA="$head"
}


supabase_project() {
  node - "$1" <<'NODE'
const { readFileSync } = require("node:fs");
const { parseEnv } = require("node:util");
try {
  const value = parseEnv(readFileSync(process.argv[2], "utf8")).NEXT_PUBLIC_SUPABASE_URL;
  const url = new URL(value);
  if (url.protocol !== "https:" || url.origin + "/" !== url.href || url.port) process.exit(1);
  if (!/^[a-z0-9.-]+$/.test(url.hostname)) process.exit(1);
  process.stdout.write(url.hostname);
} catch {
  process.exit(1);
}
NODE
}

safe_rollback_version() {
  case "$1" in
    0.*|1.0.[0-4]) return 1 ;;
  esac
}

confirm_deployment() {
  local repo="$APP_DIR/repo" active active_sha base changes answer
  local -a meta
  [[ -t 0 ]] || die "execute a atualização em terminal interativo."
  TARGET_VERSION=$(git -C "$repo" show "$SHA:package.json" |
    node -e 'const data = JSON.parse(require("node:fs").readFileSync(0, "utf8")); process.stdout.write(data.version)') ||
    die "não foi possível ler a versão do SHA pretendido."
  valid_version "$TARGET_VERSION" || die "versão SemVer inválida."
  TARGET_PROJECT=$(supabase_project "$ENV_FILE") || die "URL Supabase inválida. Confira o arquivo de ambiente."

  active=$(pointer current) || return 1
  if [[ -n "$active" ]]; then
    mapfile -t meta <"$APP_DIR/releases/$active/release.meta"
    active_sha=${meta[1]}
    git -C "$repo" cat-file -e "$active_sha^{commit}" ||
      die "SHA ativo ausente no repositório. Não é possível determinar as migrations alteradas."
    base=$active_sha
    printf 'Ativo: %s (%s)\n' "${meta[0]}" "$active_sha"
  else
    base=$(git -C "$repo" hash-object -w -t tree --stdin </dev/null) ||
      die "não foi possível calcular a base inicial."
    printf 'Ativo: nenhum artefato.\n'
  fi

  changes=$(git -C "$repo" -c core.quotePath=true diff --name-status --no-renames "$base" "$SHA" \
    -- ':(glob)supabase/migrations/**/*.sql') || die "não foi possível comparar as migrations."
  printf 'Pretendido: %s (%s)\n' "$TARGET_VERSION" "$SHA"
  if [[ -n "$changes" ]]; then
    printf 'Projeto Supabase: %s\nMigrations alteradas (A/M/D):\n%s\n' "$TARGET_PROJECT" "$changes"
    printf 'Confirme a aplicação manual e a revisão de exclusões: MIGRATIONS APLICADAS %s %s\n> ' "$SHA" "$TARGET_PROJECT"
    if ! read -r answer || [[ "$answer" != "MIGRATIONS APLICADAS $SHA $TARGET_PROJECT" ]]; then
      die "migrations sem confirmação para o SHA pretendido."
    fi
    log "Aplicação manual de migrations declarada para $SHA no projeto $TARGET_PROJECT."
  fi
  printf 'Para compilar, digite: ATUALIZAR %s %s\n> ' "$TARGET_VERSION" "$SHA"
  if ! read -r answer || [[ "$answer" != "ATUALIZAR $TARGET_VERSION $SHA" ]]; then
    die "atualização cancelada."
  fi

  unset SISGERP_RECOVER_RELEASE
  if [[ -n "$active" ]] && ! safe_rollback_version "${meta[0]}"; then
    printf 'Recuperação automática bloqueada para a versão %s por segurança.\n' "${meta[0]}"
  elif [[ -n "$active" ]]; then
    printf 'Se o banco atual for compatível com %s, digite RECUPERAR %s. Enter desativa a recuperação automática.\n> ' "$active" "$active_sha"
    read -r answer || die "confirmação de recuperação interrompida."
    if [[ -n "$answer" ]]; then
      [[ "$answer" == "RECUPERAR $active_sha" ]] || die "confirmação de recuperação inválida."
      SISGERP_RECOVER_RELEASE=$active
    fi
  fi
}

valid_version() {
  [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ && "${#1}" -le 64 ]]
}

valid_release() {
  local id="$1" dir
  [[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,150}$ ]] || return 1
  dir="$APP_DIR/releases/$id"
  [[ -d "$dir" && ! -L "$dir" && -O "$dir" && -f "$dir/release.meta" && ! -L "$dir/release.meta" &&
    -s "$dir/server.js" && ! -L "$dir/server.js" &&
    -d "$dir/.next" && ! -L "$dir/.next" && -d "$dir/.next/static" && ! -L "$dir/.next/static" &&
    -d "$dir/public" && ! -L "$dir/public" ]] || return 1
  local -a meta
  mapfile -t meta <"$dir/release.meta" || return 1
  (( ${#meta[@]} == 2 )) && valid_version "${meta[0]}" && [[ "${meta[1]}" =~ ^[0-9a-f]{40}$ ]] &&
    [[ -n "$(find "$dir/.next/static" -type f -print -quit)" ]]
}

pointer() {
  local name="$1" target id
  if [[ ! -e "$APP_DIR/$name" && ! -L "$APP_DIR/$name" ]]; then return 0; fi
  [[ -L "$APP_DIR/$name" ]] || die "$name deve ser um link gerenciado."
  target=$(readlink -- "$APP_DIR/$name")
  id="${target#releases/}"
  [[ "$target" == "releases/$id" ]] && valid_release "$id" || die "$name aponta para um artefato inválido."
  printf '%s\n' "$id"
}

point() {
  local name="$1" id="$2" temporary
  if [[ -z "$id" ]]; then
    [[ ! -L "$APP_DIR/$name" ]] || rm -- "$APP_DIR/$name"
    return
  fi
  temporary=$(mktemp -d "$APP_DIR/.link.XXXXXXXX") || return 1
  if ln -s "releases/$id" "$temporary/link" && mv -Tf -- "$temporary/link" "$APP_DIR/$name"; then
    rmdir -- "$temporary"
  else
    [[ ! -L "$temporary/link" ]] || rm -- "$temporary/link"
    rmdir -- "$temporary"
    return 1
  fi
}

healthy() {
  local reply
  reply=$(curl --noproxy '*' --silent --fail --max-time 3 --max-filesize 8192 \
    --write-out $'\n%{http_code}' "http://127.0.0.1:$PORT/api/health") || return 1
  [[ "${reply##*$'\n'}" == 200 ]] || return 1
  printf '%s' "${reply%$'\n'*}" |
    node -e 'try { process.exit(JSON.parse(require("node:fs").readFileSync(0, "utf8")).ok === true ? 0 : 1) } catch { process.exit(1) }'
}

main_pid() {
  local pid
  pid=$(systemctl show --property=MainPID --value "$SERVICE_NAME") || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  printf '%s\n' "$pid"
}

listener_matches() {
  local listeners="$1" pid="$2" address="${3:-}"
  awk -v pid="$pid" -v address="$address" '
    (address == "" || $4 == address) && index($0, "pid=" pid ",") { found = 1 }
    END { exit !found }
  ' <<<"$listeners"
}

artifact_healthy() {
  local id="$1" pid expected listeners
  expected="$APP_DIR/releases/$id"
  [[ -n "$id" ]] && systemctl is-active --quiet "$SERVICE_NAME" || return 1
  pid=$(main_pid) || return 1
  [[ "$(realpath -e -- "/proc/$pid/cwd")" == "$expected" ]] || return 1
  listeners=$(ss -H -ltnp "sport = :$PORT") || return 1
  listener_matches "$listeners" "$pid" "127.0.0.1:$PORT" && healthy || return 1
  [[ "$(main_pid)" == "$pid" && "$(realpath -e -- "/proc/$pid/cwd")" == "$expected" ]] || return 1
  listeners=$(ss -H -ltnp "sport = :$PORT") || return 1
  listener_matches "$listeners" "$pid" "127.0.0.1:$PORT"
}

restart_healthy() {
  local id="$1" attempt
  sudo -n /usr/bin/systemctl restart "$SERVICE_NAME" >/dev/null 2>&1 || return 1
  for (( attempt=1; attempt<=12; attempt++ )); do
    if artifact_healthy "$id"; then return 0; fi
    (( attempt == 12 )) || sleep 2
  done
  return 1
}

activate() {
  local target="$1" recover="${SISGERP_RECOVER_RELEASE:-}" old previous
  valid_release "$target" || die "artefato inválido: $target."
  old=$(pointer current) || return 1
  previous=$(pointer previous) || return 1
  [[ "$target" != "$old" ]] || die "o artefato já está selecionado em current."
  [[ -z "$recover" || "$recover" == "$old" ]] ||
    die "a autorização de recuperação deve corresponder ao artefato atual."
  if [[ -n "$recover" ]]; then
    local recovery_version
    read -r recovery_version <"$APP_DIR/releases/$old/release.meta"
    safe_rollback_version "$recovery_version" || die "recuperação bloqueada para a versão $recovery_version por segurança."
  fi
  if [[ -n "$old" ]]; then point previous "$old" || die "não foi possível registrar previous."; fi
  if ! point current "$target"; then
    point previous "$previous" || die "não foi possível restaurar previous após falha em current."
    die "não foi possível ativar current."
  fi
  if restart_healthy "$target"; then log "Serviço saudável com $target."; return 0; fi

  log "Ativação de $target falhou."
  if [[ -n "$recover" ]]; then
    if point current "$old" && point previous "$previous" && restart_healthy "$old"; then
      log "Artefato anterior recuperado e saudável: $old."
    else
      log "A recuperação de $old falhou. Verifique o serviço antes de continuar."
    fi
  else
    log "Recuperação automática indisponível. Confira a compatibilidade com o banco."
  fi
  return 1
}

release_ids() {
  local dir id
  for dir in "$APP_DIR"/releases/*; do
    id="${dir##*/}"
    if valid_release "$id"; then printf '%s %s\n' "$(stat -c %Y -- "$dir")" "$id"; fi
  done | sort -rn | cut -d ' ' -f 2
}

prune_releases() {
  local active prior id kept
  active=$(pointer current) || return 1
  prior=$(pointer previous) || return 1
  [[ -n "$active" ]] || return 1
  kept=1
  [[ -z "$prior" || "$prior" == "$active" ]] || kept=2
  while IFS= read -r id; do
    [[ "$id" != "$active" && "$id" != "$prior" ]] || continue
    if (( kept < KEEP_RELEASES )); then
      kept=$((kept + 1))
    else
      valid_release "$id" || return 1
      rm -rf --one-file-system -- "$APP_DIR/releases/$id" || return 1
      log "Artefato antigo removido: $id."
    fi
  done < <(release_ids)
}

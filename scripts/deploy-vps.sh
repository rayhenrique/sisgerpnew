#!/usr/bin/env bash
set -euo pipefail
if (( EUID == 0 )); then printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; fi
script_dir=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
source "$script_dir/vps-common.sh"

(( $# == 0 )) || [[ $# == 1 && "$1" == --refresh-commands ]] || die "uso: bash scripts/deploy-vps.sh [--refresh-commands]"
refresh_commands=${1:-}
instance_config
instance_lock exclusive
check_login_profile
check_environment
check_resources
check_port
check_service
pointer current >/dev/null
pointer previous >/dev/null
clone_or_check_repo
update_repo
confirm_deployment

scratch=$(mktemp -d "$APP_DIR/.build.XXXXXXXX")
trap 'rm -rf --one-file-system -- "$scratch"' EXIT
mkdir -- "$scratch/source" "$scratch/artifact"
install -m 600 -- "$ENV_FILE" "$scratch/env"
[[ "$(supabase_project "$scratch/env")" == "$TARGET_PROJECT" ]] || die "projeto Supabase mudou após a confirmação."
git -C "$APP_DIR/repo" archive "$SHA" | tar -xf - -C "$scratch/source"
cd "$scratch/source"
log "Iniciando build isolado do commit $SHA."
export NODE_ENV=production NEXT_TELEMETRY_DISABLED=1
npm ci --include=dev >/dev/null 2>&1 || { log "npm ci falhou para $SHA."; exit 1; }
npm run releases:check >/dev/null 2>&1 || { log "Changelog ou versão inválidos para $SHA."; exit 1; }
version=$(node -p 'require("./package.json").version')
[[ "$version" == "$TARGET_VERSION" ]] || die "versão do build diverge da versão confirmada."
node - "$scratch/env" >/dev/null 2>&1 <<'NODE' || { log "Build falhou para $SHA. Confira o ambiente e reproduza localmente."; exit 1; }
  const file = require("node:fs").readFileSync(process.argv[2], "utf8");
  const config = require("node:util").parseEnv(file);
  if (["NEXT_PUBLIC_SUPABASE_URL", "NEXT_PUBLIC_SUPABASE_ANON_KEY", "SUPABASE_SERVICE_ROLE_KEY"]
    .some((key) => !config[key])) process.exit(1);
  const env = {
    HOME: process.env.HOME,
    PATH: process.env.PATH,
    NODE_ENV: "production",
    NEXT_TELEMETRY_DISABLED: "1",
    NEXT_PUBLIC_SUPABASE_URL: config.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_ANON_KEY: config.NEXT_PUBLIC_SUPABASE_ANON_KEY,
  };
  const build = require("node:child_process").spawnSync("npm", ["run", "build"], { env, stdio: "ignore" });
  process.exit(build.status ?? 1);
NODE

[[ -s .next/standalone/server.js && -d .next/static && -d public ]] || die "build standalone incompleto."
for directory in .next .next/standalone .next/static public; do
  [[ ! -L "$directory" ]] || die "caminho de build não pode ser link: $directory."
done
cp -a -- .next/standalone/. "$scratch/artifact/"
for directory in .next .next/static public; do
  [[ ! -L "$scratch/artifact/$directory" ]] || die "caminho de artefato não pode ser link: $directory."
done
mkdir -p -- "$scratch/artifact/.next/static" "$scratch/artifact/public"
cp -a -- .next/static/. "$scratch/artifact/.next/static/"
cp -a -- public/. "$scratch/artifact/public/"
# O runtime recebe o ambiente compartilhado pelo Systemd.
find "$scratch/artifact" -maxdepth 1 -name '.env*' \( -type f -o -type l \) -delete
printf '%s\n%s\n' "$version" "$SHA" >"$scratch/artifact/release.meta"

id="$(date -u +%Y%m%dT%H%M%S)-v$version-${SHA:0:12}-${scratch##*.}"
[[ ! -e "$APP_DIR/releases/$id" && ! -L "$APP_DIR/releases/$id" ]] || die "identificador de artefato já existe."
mv -T -- "$scratch/artifact" "$APP_DIR/releases/$id"
valid_release "$id" || die "artefato inválido: $id."
cd "$APP_DIR"
cmp -s -- "$ENV_FILE" "$scratch/env" || die "ambiente mudou durante o build. Revise e execute novamente."
activate "$id"
prune_releases || die "serviço saudável, mas a retenção falhou."
if [[ "$refresh_commands" == --refresh-commands ]]; then
  mkdir -- "$scratch/ops"
  git -C "$APP_DIR/repo" archive "$SHA" scripts | tar -xf - -C "$scratch/ops" ||
    die "serviço saudável, mas a exportação dos comandos falhou."
  bash "$script_dir/install-vps-commands.sh" "$scratch/ops/scripts" ||
    die "serviço saudável, mas os comandos não foram atualizados. Confira o status e reinstale os comandos do SHA ativo."
fi

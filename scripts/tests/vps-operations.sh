#!/usr/bin/env bash
set -euo pipefail
(( EUID != 0 )) || { echo 'Execute o teste sem root.' >&2; exit 1; }

scripts=$(cd -- "$(dirname -- "$0")/.." && pwd)
export TEST_ROOT
TEST_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
export SISGERP_CONFIG="$TEST_ROOT/instance.conf"
export APP_DIR="$TEST_ROOT/app"
export HOME="$TEST_ROOT/home"
mkdir -m 700 -- "$HOME"
export TEST_SHA=1234567890123456789012345678901234567890
export TEST_PROJECT=fixture.supabase.co
export REAL_NODE REAL_STAT REAL_MV REAL_REALPATH
REAL_NODE=$(command -v node)
REAL_STAT=$(command -v stat)
REAL_MV=$(command -v mv)
REAL_REALPATH=$(command -v realpath)
export WINDOWS_TEST=no
if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then
  WINDOWS_TEST=yes
  test_user=fixture
  test_group=fixture
else
  test_user=$(id -un)
  test_group=$(id -gn)
fi
umask 077
mkdir "$TEST_ROOT/bin" "$TEST_ROOT/source" "$TEST_ROOT/public"
cat >"$SISGERP_CONFIG" <<CONF
DOMAIN=example.org
APP_DIR=$APP_DIR
PUBLIC_ROOT=$TEST_ROOT/public
APP_USER=$test_user
APP_GROUP=$test_group
SERVICE_NAME=fixture.service
PORT=\${PORT_OVERRIDE:-3210}
REPO_URL=https://example.org/project.git
KEEP_RELEASES=2
CONF
printf '{"version":"1.0.5"}\n' >"$TEST_ROOT/source/package.json"
mkdir -- "$TEST_ROOT/source/scripts"
cp -- "$scripts/"*.sh "$TEST_ROOT/source/scripts/"

cat >"$TEST_ROOT/stub" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "${0##*/}" in
  git)
    if [[ "$1" == clone ]]; then
      [[ "${FAIL_CLONE:-no}" != yes ]] || exit 1
      mkdir -p -- "${@: -1}/.git"
      exit
    fi
    shift 2
    if [[ "$1" == -c ]]; then shift 2; fi
    case "$1" in
      remote) echo https://example.org/project.git ;;
      status) if [[ "${DIRTY:-no}" == yes ]]; then echo ' M local'; fi ;;
      symbolic-ref) echo main ;;
      pull) [[ "${DIVERGED:-no}" != yes && ! -e "$TEST_ROOT/main-advanced" ]] ;;
      rev-parse)
        if [[ "$2" == HEAD && "${AHEAD:-no}" == yes ]]; then
          printf '%040d\n' 0
        else
          echo "$TEST_SHA"
        fi ;;
      show)
        [[ "$2" == "$TEST_SHA:package.json" ]] || exit 2
        if [[ "${ADVANCE_MAIN:-no}" == yes ]]; then touch "$TEST_ROOT/main-advanced"; fi
        cat "$TEST_ROOT/source/package.json" ;;
      hash-object) echo 4b825dc642cb6eb9a060e54bf8d69288fbee4904 ;;
      cat-file) [[ "${MISSING_ACTIVE_SHA:-no}" != yes ]] ;;
      diff) [[ "${FAIL_DIFF:-no}" != yes ]] && printf '%s' "${MIGRATION_DIFF:-}" ;;
      archive)
        [[ "$2" == "$TEST_SHA" ]] || exit 2
        printf '%s\n' "$2" >>"$TEST_ROOT/archives"
        if [[ "${3:-}" == scripts ]]; then tar -C "$TEST_ROOT/source" -cf - scripts
        else tar -C "$TEST_ROOT/source" -cf - .; fi ;;
      *) exit 2 ;;
    esac ;;
  node)
    if [[ "$*" == *process.versions.node* ]]; then echo 22
    elif [[ "$*" == *package.json* ]]; then echo 1.0.5
    elif [[ "$1" == "-" && "$WINDOWS_TEST" == yes ]]; then
      cat >/dev/null
      npm run build
    else exec "$REAL_NODE" "$@"
    fi ;;
  stat)
    if [[ "$WINDOWS_TEST" == yes && "$2" == '%u %a' ]]; then
      "$REAL_STAT" -c '%u 600' -- "${@: -1}"
    elif [[ "$WINDOWS_TEST" == yes && "$2" == '%a' && "${@: -1}" == "$APP_DIR" ]]; then
      echo 700
    else exec "$REAL_STAT" "$@"
    fi ;;
  realpath)
    if [[ "${@: -1}" == /proc/3030/cwd ]]; then
      if [[ "${WRONG_CWD:-no}" == yes ]]; then echo "$TEST_ROOT/other"; else cat "$TEST_ROOT/running"; fi
    else exec "$REAL_REALPATH" "$@"
    fi ;;
  id) echo fixture ;;
  mv)
    if [[ "$WINDOWS_TEST" == yes && -L "${@: -2:1}" ]]; then
      link=$(readlink "${@: -2:1}")
      rm -f -- "${@: -2}"
      ln -s "$link" "${@: -1}"
    else exec "$REAL_MV" "$@"
    fi ;;
  npm)
    if [[ "$*" == "run build" ]]; then
      [[ ! -e "$(dirname -- "$0")/../fail-build" ]] || exit 1
      if [[ -e "$(dirname -- "$0")/../change-env" ]]; then
        printf '# manutenção concorrente\n' >>"$(dirname -- "$0")/../app/shared/.env.local"
      fi
      mkdir -p .next/standalone .next/static public
      echo '// servidor de teste' >.next/standalone/server.js
      echo asset >.next/static/test.js
      echo public >public/test.txt
    fi ;;
  sudo)
    [[ "${@: -3}" == '/usr/bin/systemctl restart fixture.service' ]] || exit 2
    if [[ "$2" != -l ]]; then
      printf '%s\n' restart >>"$TEST_ROOT/restarts"
      printf '%s/%s\n' "$APP_DIR" "$(readlink "$APP_DIR/current")" >"$TEST_ROOT/running"
    fi ;;
  systemctl)
    if [[ "$1" == show && "$2" == --all ]]; then
      source "$SISGERP_CONFIG"
      printf 'LoadState=loaded\nUser=%s\nGroup=%s\nWorkingDirectory=%s/current\nEnvironmentFiles=%s\n' \
        "${WRONG_USER:-$APP_USER}" "$APP_GROUP" "$APP_DIR" "${UNIT_ENV_FILE:-}"
    elif [[ "$1" == show ]]; then echo 3030
    fi ;;
  curl)
    case "${HEALTH_MODE:-good}" in
      bad) printf '{"ok":true}\n500\n' ;;
      false-json) printf '{"ok":"true"}\n200\n' ;;
      fail-first)
        if [[ $(wc -l <"$TEST_ROOT/restarts") == 1 ]]; then printf '{"ok":false}\n200\n'
        else printf '{"ok":true}\n200\n'; fi ;;
      *) printf '{"ok":true}\n200\n' ;;
    esac ;;
  df) printf 'header\nfake 5000000 0 5000000 0%% /\n' ;;
  awk)
    if [[ "${@: -1}" == /proc/meminfo ]]; then exit 0; fi
    command /usr/bin/awk "$@" ;;
  ss)
    if [[ "${PORT_IN_USE:-no}" == yes ]]; then printf "LISTEN outra aplicação\n"; exit; fi
    if [[ -f "$TEST_ROOT/running" ]]; then
      printf 'LISTEN 0 511 127.0.0.1:3210 0.0.0.0:* users:(("node",pid=%s,fd=17))\n' "${SOCKET_PID:-3030}"
    fi ;;
  journalctl) [[ "$*" == "--unit=fixture.service --lines=100 --no-pager" ]] ;;
  sleep) : ;;
  flock) [[ "${LOCKED:-no}" != yes ]] ;;
  *) exit 2 ;;
esac
STUB
for name in git node stat realpath npm sudo systemctl curl df awk ss journalctl sleep; do
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/$name"
done
if [[ "$WINDOWS_TEST" == yes ]]; then
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/id"
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/mv"
fi
if ! command -v flock >/dev/null; then install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/flock"; fi
export PATH="$TEST_ROOT/bin:$PATH"

update_input() {
  if [[ -n "${MIGRATION_DIFF:-}" ]]; then
    printf '%s\n' "${MIGRATION_ANSWER:-MIGRATIONS APLICADAS $TEST_SHA $TEST_PROJECT}"
  fi
  printf '%s\n' "${UPDATE_ANSWER:-ATUALIZAR 1.0.5 $TEST_SHA}" "${RECOVERY_ANSWER:-}"
}
tty_update() {
  local cmd
  printf -v cmd '%q ' "$@"
  update_input | script -q -e -c "$cmd" /dev/null
}
run() {
  if [[ "$1" == deploy ]]; then
    tty_update bash "$scripts/deploy-vps.sh" "${@:2}"
  else
    bash "$scripts/$1-vps.sh" "${@:2}"
  fi
}
reject() { if run "$@"; then printf 'Falha esperada em %s\n' "$*" >&2; exit 1; fi; }
current() { readlink "$APP_DIR/current"; }

# Exercita o setup do usuário com dois homes privados e o Systemd/Git simulados.
setup_case() (
  mode=$1 district=$2 test_port=$3
  export HOME="$TEST_ROOT/home-$district"
  unset SISGERP_CONFIG
  mkdir -p -- "$HOME/htdocs/$district.example.org"
  chmod 700 "$HOME"
  python3 "$scripts/tests/vps-setup-dialog.py" "$mode" "$scripts/setup-instance.sh" \
    "$district" "$district.example.org" "$test_user" "$test_group" "$test_port"
)
setup_case dry aurora 3101
[[ ! -e "$TEST_ROOT/home-aurora/.config" && ! -e "$TEST_ROOT/home-aurora/.local" ]]
PORT_IN_USE=yes setup_case port aurora 3101
[[ ! -e "$TEST_ROOT/home-aurora/.config" ]]
mkdir -p "$TEST_ROOT/home-aurora/.local/share/sisgerp"
ln -s "$TEST_ROOT/public" "$TEST_ROOT/home-aurora/.local/share/sisgerp/aurora"
setup_case dir aurora 3101
[[ -L "$TEST_ROOT/home-aurora/.local/share/sisgerp/aurora" ]]
rm -- "$TEST_ROOT/home-aurora/.local/share/sisgerp/aurora"
FAIL_CLONE=yes setup_case fail aurora 3101
aurora="$TEST_ROOT/home-aurora/.local/share/sisgerp/aurora"
[[ -f "$aurora/shared/.env.local" && ! -d "$aurora/repo/.git" ]]
env_before=$(cksum "$aurora/shared/.env.local")
setup_case resume aurora 3101
setup_case resume aurora 3101
[[ -d "$aurora/repo/.git" && "$(cksum "$aurora/shared/.env.local")" == "$env_before" ]]
[[ "$(stat -c %a "$aurora/shared/.env.local")" == 600 ]]
setup_case new serra 3102
serra="$TEST_ROOT/home-serra/.local/share/sisgerp/serra"
[[ -d "$serra/repo/.git" && -f "$serra/shared/sisgerp-serra.service" ]]
[[ -f "$aurora/shared/sisgerp-aurora.service" && ! -e "$aurora/current" ]]
grep -q '^ENABLE_BACKUP_MODULE=false$' "$serra/shared/.env.local"
grep -q '^ENABLE_PAINEL_GESTOR=false$' "$serra/shared/.env.local"
(
  export HOME="$TEST_ROOT/home-aurora"
  export SISGERP_CONFIG="$HOME/.config/sisgerp/instance.conf"
  sed -i 's/^SERVICE_NAME=.*/SERVICE_NAME=sisgerp.service/' "$SISGERP_CONFIG"
  before=$(cksum "$SISGERP_CONFIG" "$aurora/shared/.env.local")
  python3 "$scripts/tests/vps-setup-dialog.py" reject "$scripts/setup-instance.sh" aurora aurora.example.org "$test_user" "$test_group" 3101
  [[ "$(cksum "$SISGERP_CONFIG" "$aurora/shared/.env.local")" == "$before" ]]
)
if bash "$scripts/setup-instance-admin.sh" --dry-run aurora aurora.example.org "$test_user" "$test_group" 3101; then
  echo 'O helper administrativo aceitou usuário sem privilégio.' >&2
  exit 1
fi
printf '%s\n' 'Setup: retomada, dry-run, credenciais sem eco, preservação do legado e dois homes independentes verificados.'

run install
env_file="$APP_DIR/shared/.env.local"
mkdir -- "$APP_DIR/repo/scripts"
cp -- "$scripts/status-vps.sh" "$scripts/vps-common.sh" "$APP_DIR/repo/scripts/"
if bash "$APP_DIR/repo/scripts/status-vps.sh"; then
  echo 'O checkout gerenciado não deve executar scripts de operação.' >&2
  exit 1
fi
printf '%s\n' NEXT_PUBLIC_SUPABASE_URL=https://fixture.supabase.co NEXT_PUBLIC_SUPABASE_ANON_KEY=fake SUPABASE_SERVICE_ROLE_KEY=fake >"$env_file"
cp "$env_file" "$TEST_ROOT/env.original"
cp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
run install
cmp "$env_file" "$TEST_ROOT/env.original"
cmp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
PORT_OVERRIDE=3211 reject install
cmp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
bash "$scripts/install-vps-commands.sh"
ops="$HOME/.local/bin/.sisgerp-ops"
link_before=$(readlink -- "$ops/current")
bash "$scripts/install-vps-commands.sh"
[[ "$(readlink -- "$ops/current")" == "$link_before" ]]
for installed in sisgerp-update sisgerp-status sisgerp-rollback sisgerp-logs sisgerp-restart; do
  [[ -x "$HOME/.local/bin/$installed" ]]
done
if [[ "$WINDOWS_TEST" == no ]]; then
  # O PATH do processo pai não contém os atalhos.
  verify_login() {
    PATH=/usr/bin:/bin bash --login -c '
      for item in status update rollback logs restart; do
        [[ "$(command -v "sisgerp-$item")" == "$HOME/.local/bin/sisgerp-$item" ]] || exit 1
      done
      local_path=":$HOME/.local/bin:"
      path_elements=":$PATH:"
      remainder=${path_elements#*"$local_path"}
      [[ "$remainder" != "$path_elements" && ":$remainder" != *"$local_path"* ]]
    '
  }
  verify_login
  for profile in .bash_profile .bash_login .profile; do
    (
      export HOME="$TEST_ROOT/login-${profile#.}"
      mkdir -m 770 -- "$HOME"
      printf '%s\n' 'export PATH=/usr/bin:/bin' 'export PROFILE_ORIGINAL=preservado' >"$HOME/$profile"
      cp -- "$HOME/$profile" "$TEST_ROOT/original"
      if bash "$scripts/install-vps-commands.sh"; then exit 1; fi
      cmp -- "$HOME/$profile" "$TEST_ROOT/original"
      chmod go-w -- "$HOME"
      [[ "$(stat -c %a -- "$HOME")" == 750 ]]
      if [[ "$profile" != .profile ]]; then printf '# perfil de menor precedência\n' >"$HOME/.profile"; fi
      bash "$scripts/install-vps-commands.sh"
      cp -- "$HOME/$profile" "$TEST_ROOT/profile-installed"
      bash "$scripts/install-vps-commands.sh"
      cmp -- "$HOME/$profile" "$TEST_ROOT/profile-installed"
      grep -Fxq 'export PROFILE_ORIGINAL=preservado' "$HOME/$profile"
      if [[ "$profile" != .profile ]]; then
        [[ "$(cat "$HOME/.profile")" == '# perfil de menor precedência' ]]
      fi
      verify_login
    )
  done
fi
tty_update "$HOME/.local/bin/sisgerp-update"
first=$(current)
"$HOME/.local/bin/sisgerp-status"
"$HOME/.local/bin/sisgerp-logs" >/dev/null
"$HOME/.local/bin/sisgerp-logs" --service
"$HOME/.local/bin/sisgerp-restart"
[[ -s "$APP_DIR/$first/.next/static/test.js" && -s "$APP_DIR/$first/public/test.txt" ]]
WRONG_CWD=yes reject status
SOCKET_PID=4040 reject status
SOCKET_PID=4040 reject deploy
WRONG_USER=other reject deploy
UNIT_ENV_FILE=/tmp/configurable-by-user reject deploy

if [[ "$WINDOWS_TEST" == no ]]; then
  login="$HOME/.bash_profile"
  printf "# perfil de maior precedência\n" >"$login"
  chmod g+w -- "$login"
  cp -- "$TEST_ROOT/archives" "$TEST_ROOT/archives-before-login-check"
  if run deploy >"$TEST_ROOT/login-error" 2>&1; then exit 1; fi
  grep -Fq "chmod go-w" "$TEST_ROOT/login-error"
  cmp -- "$TEST_ROOT/archives" "$TEST_ROOT/archives-before-login-check"
  [[ "$(current)" == "$first" ]]
  chmod go-w -- "$login"
fi

DIVERGED=yes reject deploy
AHEAD=yes reject deploy
DIRTY=yes reject deploy
MISSING_ACTIVE_SHA=yes reject deploy
FAIL_DIFF=yes reject deploy
UPDATE_ANSWER="ATUALIZAR 1.0.5 outro-sha" reject deploy
change=$(printf 'A\tsupabase/migrations/010.sql\nM\tsupabase/migrations/011.sql\nD\tsupabase/migrations/012.sql')
MIGRATION_DIFF="$change" MIGRATION_ANSWER="MIGRATIONS APLICADAS outro-sha $TEST_PROJECT" reject deploy
MIGRATION_DIFF="$change" MIGRATION_ANSWER="MIGRATIONS APLICADAS $TEST_SHA projeto-errado.supabase.co" reject deploy
[[ "$(current)" == "$first" ]]
touch "$TEST_ROOT/fail-build"
reject deploy
rm -- "$TEST_ROOT/fail-build"
touch "$TEST_ROOT/change-env"
reject deploy
[[ "$(current)" == "$first" ]]
cp "$TEST_ROOT/env.original" "$env_file"
rm -- "$TEST_ROOT/change-env"
if [[ "$(command -v flock)" == "$TEST_ROOT/bin/flock" ]]; then
  LOCKED=yes reject deploy
else
  (flock -xn 8; reject deploy) 8>>"$APP_DIR/shared/operations.lock"
fi
[[ "$(current)" == "$first" ]]

MIGRATION_DIFF="$change" run deploy
second=$(current)
[[ "$(readlink "$APP_DIR/previous")" == "$first" ]]
reject rollback ../outside --db-compatible
reject rollback previous </dev/null
mkdir "$TEST_ROOT/outside"
ln -s "$TEST_ROOT/outside" "$APP_DIR/releases/linked"
reject rollback linked --db-compatible
run rollback previous --db-compatible
[[ "$(current)" == "$first" && "$(readlink "$APP_DIR/previous")" == "$second" ]]
printf -v rollback_cmd '%q ' "$HOME/.local/bin/sisgerp-rollback"
printf 'SIM\n' | script -q -e -c "$rollback_cmd" /dev/null
[[ "$(current)" == "$second" ]]
cp "$APP_DIR/$first/release.meta" "$TEST_ROOT/release.original"
printf '1.0.4\n%s\n' "$TEST_SHA" >"$APP_DIR/$first/release.meta"
reject rollback previous --db-compatible
cp "$TEST_ROOT/release.original" "$APP_DIR/$first/release.meta"
run rollback previous --db-compatible

: >"$TEST_ROOT/restarts"
RECOVERY_ANSWER="RECUPERAR outro-sha" reject deploy
[[ "$(current)" == "$first" && ! -s "$TEST_ROOT/restarts" ]]
RECOVERY_ANSWER="RECUPERAR $TEST_SHA" HEALTH_MODE=fail-first reject deploy
[[ "$(current)" == "$first" && "$(wc -l <"$TEST_ROOT/restarts")" == 2 ]]
: >"$TEST_ROOT/restarts"
SISGERP_RECOVER_RELEASE="${first#releases/}" HEALTH_MODE=bad reject rollback previous --db-compatible
[[ "$(current)" == "$first" && "$(readlink "$APP_DIR/previous")" == "$second" &&
  "$(wc -l <"$TEST_ROOT/restarts")" == 2 ]]
HEALTH_MODE=false-json reject status

printf '# alteração de comandos\n' >>"$TEST_ROOT/source/scripts/sisgerp-command.sh"
: >"$TEST_ROOT/restarts"
if HEALTH_MODE=fail-first RECOVERY_ANSWER="RECUPERAR $TEST_SHA" tty_update "$HOME/.local/bin/sisgerp-update"; then
  echo 'Falha esperada em atualização com healthcheck inválido.' >&2
  exit 1
fi
[[ "$(readlink -- "$ops/current")" == "$link_before" && "$(current)" == "$first" ]]
ADVANCE_MAIN=yes tty_update "$HOME/.local/bin/sisgerp-update"
[[ -f "$TEST_ROOT/main-advanced" ]]
rm -- "$TEST_ROOT/main-advanced"
[[ "$(readlink -- "$ops/current")" != "$link_before" ]]
[[ "$(find "$ops" -maxdepth 1 -name '.install.*' -print -quit)" == '' ]]
[[ "$(sort -u "$TEST_ROOT/archives")" == "$TEST_SHA" ]]
[[ "$(readlink "$APP_DIR/previous")" == "$first" && ! -e "$APP_DIR/$second" ]]
[[ -L "$APP_DIR/releases/linked" && -d "$TEST_ROOT/outside" ]]
run status
printf '%s\n' 'Instalação repetida, divergência, build, lock, saúde, recuperação, rollback e retenção verificados.'

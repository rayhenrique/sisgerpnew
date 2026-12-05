#!/usr/bin/env bash
set -euo pipefail
(( EUID != 0 )) || { echo 'Execute o teste sem root.' >&2; exit 1; }

scripts=$(cd -- "$(dirname -- "$0")/.." && pwd)
export TEST_ROOT
TEST_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
export SISGERP_CONFIG="$TEST_ROOT/instance.conf"
export APP_DIR="$TEST_ROOT/app"
export TEST_SHA=1234567890123456789012345678901234567890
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
printf '{"version":"1.0.1"}\n' >"$TEST_ROOT/source/package.json"

cat >"$TEST_ROOT/stub" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "${0##*/}" in
  git)
    if [[ "$1" == clone ]]; then
      mkdir -p -- "${@: -1}/.git"
      exit
    fi
    shift 2
    case "$1" in
      remote) echo https://example.org/project.git ;;
      status) if [[ "${DIRTY:-no}" == yes ]]; then echo ' M local'; fi ;;
      symbolic-ref) echo main ;;
      pull) [[ "${DIVERGED:-no}" != yes ]] ;;
      rev-parse)
        if [[ "$2" == HEAD && "${AHEAD:-no}" == yes ]]; then
          printf '%040d\n' 0
        else
          echo "$TEST_SHA"
        fi ;;
      archive) tar -C "$TEST_ROOT/source" -cf - . ;;
      *) exit 2 ;;
    esac ;;
  node)
    if [[ "$*" == *process.versions.node* ]]; then echo 22
    elif [[ "$*" == *package.json* ]]; then echo 1.0.1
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
      [[ "${FAIL_BUILD:-no}" != yes ]] || exit 1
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
    if [[ -f "$TEST_ROOT/running" ]]; then
      printf 'LISTEN 0 511 127.0.0.1:3210 0.0.0.0:* users:(("node",pid=%s,fd=17))\n' "${SOCKET_PID:-3030}"
    fi ;;
  sleep) : ;;
  flock) [[ "${LOCKED:-no}" != yes ]] ;;
  *) exit 2 ;;
esac
STUB
for name in git node stat realpath npm sudo systemctl curl df awk ss sleep; do
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/$name"
done
if [[ "$WINDOWS_TEST" == yes ]]; then
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/id"
  install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/mv"
fi
if ! command -v flock >/dev/null; then install -m 755 "$TEST_ROOT/stub" "$TEST_ROOT/bin/flock"; fi
export PATH="$TEST_ROOT/bin:$PATH"

run() { bash "$scripts/$1-vps.sh" "${@:2}"; }
reject() { if run "$@"; then printf 'Falha esperada em %s\n' "$*" >&2; exit 1; fi; }
current() { readlink "$APP_DIR/current"; }

run install
env_file="$APP_DIR/shared/.env.local"
mkdir -- "$APP_DIR/repo/scripts"
cp -- "$scripts/status-vps.sh" "$scripts/vps-common.sh" "$APP_DIR/repo/scripts/"
if bash "$APP_DIR/repo/scripts/status-vps.sh"; then
  echo 'O checkout gerenciado não deve executar scripts de operação.' >&2
  exit 1
fi
printf '%s\n' NEXT_PUBLIC_SUPABASE_URL=https://example.org NEXT_PUBLIC_SUPABASE_ANON_KEY=fake SUPABASE_SERVICE_ROLE_KEY=fake >"$env_file"
cp "$env_file" "$TEST_ROOT/env.original"
cp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
run install
cmp "$env_file" "$TEST_ROOT/env.original"
cmp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
PORT_OVERRIDE=3211 reject install
cmp "$APP_DIR/shared/fixture.service" "$TEST_ROOT/unit.original"
run deploy
first=$(current)
run status
[[ -s "$APP_DIR/$first/.next/static/test.js" && -s "$APP_DIR/$first/public/test.txt" ]]
WRONG_CWD=yes reject status
SOCKET_PID=4040 reject status
SOCKET_PID=4040 reject deploy
WRONG_USER=other reject deploy
UNIT_ENV_FILE=/tmp/configurable-by-user reject deploy

DIVERGED=yes reject deploy
AHEAD=yes reject deploy
DIRTY=yes reject deploy
FAIL_BUILD=yes reject deploy
if [[ "$(command -v flock)" == "$TEST_ROOT/bin/flock" ]]; then
  LOCKED=yes reject deploy
else
  (flock -xn 8; reject deploy) 8>>"$APP_DIR/shared/operations.lock"
fi
[[ "$(current)" == "$first" ]]

run deploy
second=$(current)
[[ "$(readlink "$APP_DIR/previous")" == "$first" ]]
reject rollback ../outside --db-compatible
reject rollback previous </dev/null
mkdir "$TEST_ROOT/outside"
ln -s "$TEST_ROOT/outside" "$APP_DIR/releases/linked"
reject rollback linked --db-compatible
run rollback previous --db-compatible
[[ "$(current)" == "$first" && "$(readlink "$APP_DIR/previous")" == "$second" ]]

: >"$TEST_ROOT/restarts"
SISGERP_RECOVER_RELEASE=stale reject deploy
[[ "$(current)" == "$first" && ! -s "$TEST_ROOT/restarts" ]]
SISGERP_RECOVER_RELEASE="${first#releases/}" HEALTH_MODE=fail-first reject deploy
[[ "$(current)" == "$first" && "$(wc -l <"$TEST_ROOT/restarts")" == 2 ]]
: >"$TEST_ROOT/restarts"
SISGERP_RECOVER_RELEASE="${first#releases/}" HEALTH_MODE=bad reject rollback previous --db-compatible
[[ "$(current)" == "$first" && "$(readlink "$APP_DIR/previous")" == "$second" &&
  "$(wc -l <"$TEST_ROOT/restarts")" == 2 ]]
HEALTH_MODE=false-json reject status

run deploy
[[ "$(readlink "$APP_DIR/previous")" == "$first" && ! -e "$APP_DIR/$second" ]]
[[ -L "$APP_DIR/releases/linked" && -d "$TEST_ROOT/outside" ]]
run status
printf '%s\n' 'Instalação repetida, divergência, build, lock, saúde, recuperação, rollback e retenção verificados.'

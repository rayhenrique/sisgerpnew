#!/usr/bin/env bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
unset ENV BASH_ENV
(( EUID == 0 )) || { echo 'Etapa administrativa: use uma cópia revisada e protegida por root.' >&2; exit 1; }
umask 077
die() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

trusted() {
  local path="$1" owner mode
  while :; do
    [[ -e "$path" && ! -L "$path" ]] || die "caminho administrativo inválido: $path."
    read -r owner mode < <(stat -c '%u %a' -- "$path")
    [[ "$owner" == 0 ]] && (( (8#$mode & 022) == 0 )) ||
      die "cópia administrativa gravável por terceiros: $path."
    [[ "$path" != / ]] || break
    path=$(dirname -- "$path")
  done
}
source_path=$(realpath -e -- "${BASH_SOURCE[0]}")
trusted "$source_path"
template=$(dirname -- "$(dirname -- "$source_path")")/deploy/sisgerp.service
trusted "$template"
[[ -f "$template" && -x /usr/bin/node ]] || die "template confiável e /usr/bin/node são obrigatórios."

dry=no
if [[ "${1:-}" == --dry-run ]]; then dry=yes; shift; fi
(( $# == 5 )) || die "uso: setup-instance-admin.sh [--dry-run] ID DOMINIO USUARIO GRUPO PORTA"
id=$1 domain=$2 user=$3 group=$4 port=$5
[[ "$id" =~ ^[a-z0-9][a-z0-9-]{0,31}$ && "$domain" =~ ^[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*$ &&
  "$domain" != *..* && "$user" =~ ^[a-z_][a-z0-9_-]*$ && "$group" =~ ^[a-z_][a-z0-9_-]*$ ]] ||
  die "identificador, domínio, usuário ou grupo inválido."
[[ "$port" =~ ^[1-9][0-9]{3,4}$ ]] && (( port >= 1024 && port <= 65535 )) || die "porta inválida."
passwd=$(getent passwd "$user") || die "usuário inexistente."
IFS=: read -r _ _ uid _ _ home _ <<<"$passwd"
(( uid >= 1000 )) && [[ "$(id -gn "$user")" == "$group" ]] || die "use o usuário dedicado e seu grupo primário."
[[ "$home" =~ ^/home/[A-Za-z0-9_-]+$ && "$(realpath -e -- "$home")" == "$home" ]] || die "home fora do layout CloudPanel."
app="$home/.local/share/sisgerp/$id"
env_file="$app/shared/.env.local"
unit="sisgerp-$id.service"
unit_file="/etc/systemd/system/$unit"
sudo_file="/etc/sudoers.d/sisgerp-$id"

render_unit() {
  sed -e "s|@APP_USER@|$user|g" -e "s|@APP_GROUP@|$group|g" \
    -e "s|@APP_DIR@|$app|g" -e "s|@ENV_FILE@|$env_file|g" -e "s|@PORT@|$port|g" "$template"
}
render_sudo() { printf '%s ALL=(root) NOPASSWD: /usr/bin/systemctl restart %s\n' "$user" "$unit"; }

check_targets() {
  local fragment dropins listener other unit_text units
  fragment=$(systemctl show --property=FragmentPath --value "$unit") || die "não foi possível consultar o Systemd."
  dropins=$(systemctl show --property=DropInPaths --value "$unit") || die "não foi possível consultar os drop-ins."
  [[ -z "$fragment" || "$fragment" == "$unit_file" ]] || die "serviço existe em outro caminho."
  [[ -z "$dropins" ]] || die "serviço existente com drop-ins; revise manualmente."
  if [[ -e "$unit_file" || -L "$unit_file" ]]; then
    trusted "$unit_file"
    [[ -f "$unit_file" ]] && render_unit | cmp -s - "$unit_file" || die "unit existente diverge."
  fi
  if [[ -e "$sudo_file" || -L "$sudo_file" ]]; then
    trusted "$sudo_file"
    [[ -f "$sudo_file" && "$(stat -c %a -- "$sudo_file")" == 440 ]] &&
      render_sudo | cmp -s - "$sudo_file" || die "sudoers existente diverge."
  fi
  units=$(systemctl list-unit-files 'sisgerp*.service' --no-legend --no-pager | awk '{print $1}') || die "não foi possível listar serviços SISGERP."
  while IFS= read -r other; do
    [[ "$other" =~ ^sisgerp[A-Za-z0-9_.-]*\.service$ && "$other" != "$unit" ]] || continue
    unit_text=$(systemctl cat -- "$other") || die "não foi possível ler $other."
    if grep -Eq "(^|[[:space:]])PORT=$port([[:space:]]|$)|^User=$user$" <<<"$unit_text"; then
      die "porta ou usuário já reservado por $other."
    fi
  done <<<"$units"
  listener=$(ss -H -ltnp "sport = :$port") || die "não foi possível verificar a porta."
  if [[ -n "$listener" ]]; then
    local pid
    pid=$(systemctl show --property=MainPID --value "$unit")
    [[ "$pid" =~ ^[1-9][0-9]*$ && "$listener" == *"pid=$pid,"* ]] || die "porta em uso."
  fi
}

check_targets
printf 'Preparar %s (%s, 127.0.0.1:%s) para %s:%s.\n' "$unit" "$domain" "$port" "$user" "$group"
[[ "$dry" == no ]] || exit 0
[[ -t 0 ]] || die "use um terminal interativo."
printf 'Digite INSTALAR %s para confirmar: ' "$unit"
read -r answer
[[ "$answer" == "INSTALAR $unit" ]] || die "instalação cancelada."

lock=/run/sisgerp-setup.lock
if [[ -e "$lock" || -L "$lock" ]]; then trusted "$lock"; [[ -f "$lock" ]] || die "lock inválido."; fi
exec 9>>"$lock"
flock -x 9
check_targets

# O administrador lê apenas o template protegido. Arquivos do usuário não são importados.
work=$(mktemp -d /run/sisgerp-setup.XXXXXXXX)
trap 'rm -rf --one-file-system -- "$work"' EXIT
trusted /etc/systemd/system
trusted /etc/sudoers.d
render_sudo >"$work/sudo"
visudo -cf "$work/sudo" >/dev/null
visudo -c >/dev/null
if [[ ! -e "$unit_file" ]]; then
  unit_stage=$(mktemp /etc/systemd/system/.sisgerp.XXXXXXXX)
  if ! render_unit >"$unit_stage" || ! chmod 644 "$unit_stage" || ! ln -T -- "$unit_stage" "$unit_file"; then
    rm -f -- "$unit_stage"
    die "não foi possível criar a unit."
  fi
  rm -f -- "$unit_stage"
fi
if [[ ! -e "$sudo_file" ]]; then
  sudo_stage=$(mktemp /etc/sudoers.d/.sisgerp.XXXXXXXX)
  if ! install -m 440 -- "$work/sudo" "$sudo_stage" || ! ln -T -- "$sudo_stage" "$sudo_file"; then
    rm -f -- "$sudo_stage"
    die "não foi possível criar sudoers."
  fi
  rm -f -- "$sudo_stage"
fi
systemctl daemon-reload
systemctl enable "$unit"
printf 'Unit preparada. Retome como %s com setup-instance.sh --deploy.\n' "$user"

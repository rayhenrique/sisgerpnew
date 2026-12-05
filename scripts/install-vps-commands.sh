#!/usr/bin/env bash
set -euo pipefail
(( EUID != 0 )) || { printf '%s\n' 'Execute como o usuário da instância.' >&2; exit 1; }
script_dir=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
source "$script_dir/vps-common.sh"

(( $# <= 1 )) || die "uso: bash scripts/install-vps-commands.sh [diretório de scripts]"
instance_config
source_dir=${1:-$script_dir}
[[ -d "$source_dir" && ! -L "$source_dir" ]] || die "diretório de scripts inválido."
bin="$HOME/.local/bin"
ops="$bin/.sisgerp-ops"
for dir in "$HOME" "$HOME/.local" "$bin" "$ops" "$ops/bundles"; do
  [[ -e "$dir" || -L "$dir" ]] || mkdir -m 700 -- "$dir"
  managed_dir "$dir"
  mode=$(stat -c %a -- "$dir")
  (( (8#$mode & 022) == 0 )) || die "diretório gravável por terceiros: $dir."
done
lock="$ops/install.lock"
[[ ! -L "$lock" && ( ! -e "$lock" || ( -f "$lock" && -O "$lock" ) ) ]] || die "lock de comandos inválido."
exec 8>>"$lock"
flock -x 8

# O Bash lê somente o primeiro arquivo de login disponível nesta ordem.
login_profile="$HOME/.profile"
for candidate in "$HOME/.bash_profile" "$HOME/.bash_login" "$login_profile"; do
  if [[ -e "$candidate" || -L "$candidate" ]]; then
    login_profile="$candidate"
    break
  fi
done
path_marker='# SISGERP: PATH dos comandos operacionais'
if [[ -e "$login_profile" || -L "$login_profile" ]]; then
  [[ -f "$login_profile" && ! -L "$login_profile" && -O "$login_profile" &&
    -r "$login_profile" && -w "$login_profile" ]] ||
    die "arquivo de login inseguro ou sem acesso: $login_profile."
  mode=$(stat -c %a -- "$login_profile")
  (( (8#$mode & 022) == 0 )) || die "arquivo de login gravável por terceiros: $login_profile."
fi

commands=(sisgerp-update sisgerp-status sisgerp-rollback sisgerp-logs sisgerp-restart)
files=(sisgerp-command.sh install-vps-commands.sh vps-common.sh deploy-vps.sh status-vps.sh rollback-vps.sh)
alias_target=.sisgerp-ops/current/sisgerp-command.sh
for command_name in "${commands[@]}"; do
  entry="$bin/$command_name"
  if [[ -e "$entry" || -L "$entry" ]]; then
    [[ -L "$entry" && "$(readlink -- "$entry")" == "$alias_target" ]] ||
      die "comando existente fora da instalação gerenciada: $entry."
  fi
done
[[ ! -e "$ops/current" || -L "$ops/current" ]] || die "ponteiro de comandos inválido."

stage=$(mktemp -d "$ops/.install.XXXXXXXX")
trap 'rm -rf --one-file-system -- "$stage"' EXIT
for file in "${files[@]}"; do
  [[ -f "$source_dir/$file" && ! -L "$source_dir/$file" ]] || die "script ausente ou inválido: $file."
  install -m 700 -- "$source_dir/$file" "$stage/$file"
  bash -n "$stage/$file" || die "script inválido: $file."
done
digest=$(cd -- "$stage" && sha256sum -- "${files[@]}" | sha256sum)
digest=${digest%% *}
target="$ops/bundles/$digest"
if [[ -e "$target" || -L "$target" ]]; then
  managed_dir "$target"
  for file in "${files[@]}"; do
    if [[ ! -f "$target/$file" || -L "$target/$file" || ! -O "$target/$file" || ! -x "$target/$file" ]] ||
      ! cmp -s -- "$stage/$file" "$target/$file"; then
      die "bundle existente divergente."
    fi
  done
else
  mv -T -- "$stage" "$target"
fi
for command_name in "${commands[@]}"; do
  [[ -L "$bin/$command_name" ]] || ln -s -- "$alias_target" "$bin/$command_name"
done
if [[ ! -L "$ops/current" || "$(readlink -- "$ops/current")" != "bundles/$digest" ]]; then
  [[ -d "$stage" ]] || mkdir -m 700 -- "$stage"
  ln -s -- "bundles/$digest" "$stage/link"
  mv -Tf -- "$stage/link" "$ops/current"
fi
if [[ ! -f "$login_profile" ]] || ! grep -Fxq -- "$path_marker" "$login_profile"; then
  {
    printf '\n%s\n' "$path_marker"
    cat <<'PROFILE'
case ":${PATH:-}:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin${PATH:+:$PATH}" ;;
esac
PROFILE
  } >>"$login_profile"
fi
printf 'Comandos SISGERP disponíveis em %s em novas sessões Bash de login.\n' "$bin"

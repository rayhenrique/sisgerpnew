# Adoção legada em Olho d’Água

Faça a adoção em janela de manutenção. Confirme no registro do último deploy que o build atendendo produção é `0.1.0` do commit `6a0671a34a3d92ecfaa7c86105aeda412f24365d`. Preserve o diretório legado. Mantenha o proxy e a instalação PM2 existentes.

## 1. Backup e conferência administrativa

```bash
sudo -i
set -euo pipefail
umask 077
old=/home/sisgerp-olhodagua/htdocs/olhodagua.sisgerp.com
backup=$(mktemp -d /root/sisgerp-olhodagua.XXXXXXXX)
systemctl cat sisgerp.service >"$backup/systemd.txt"
systemctl show -p FragmentPath -p DropInPaths -p User -p Group -p WorkingDirectory -p ExecStart -p EnvironmentFiles sisgerp.service >"$backup/systemd-effective.txt"
nginx -T >"$backup/nginx.txt" 2>"$backup/nginx-check.txt"
runuser -u sisgerp-olhodagua -- cat "$old/.env.local" >"$backup/env.local"
printf 'Backup em %s\n' "$backup"
exit
```

Revise o backup da unit, incluindo drop-ins e hooks. Confirme que a unit e o ambiente correspondem aos caminhos abaixo e que os comandos da aplicação rodam como `sisgerp-olhodagua`. Pare se houver configurações adicionais de runtime que precisem ser preservadas ou se o serviço atual estiver indisponível.

## 2. Preparação como usuário da instância

```bash
sudo -iu sisgerp-olhodagua
set -euo pipefail
umask 077
old=/home/sisgerp-olhodagua/htdocs/olhodagua.sisgerp.com
app="$HOME/apps/olhodagua"
ops="$HOME/sisgerp-adocao"
url=https://github.com/rayhenrique/sisgerpnew.git
if [[ ! -e "$ops" && ! -L "$ops" ]]; then
  git clone --branch main --single-branch --no-tags "$url" "$ops"
fi
test "$(git -C "$ops" remote get-url origin)" = "$url"
test "$(git -C "$ops" symbolic-ref --short HEAD)" = main
git -C "$ops" pull --ff-only origin main
test "$(git -C "$ops" rev-parse HEAD)" = "$(git -C "$ops" rev-parse origin/main)"
test -s "$old/.env.local"
test ! -L "$old/.env.local"
test "$(/usr/bin/node -p 'process.versions.node.split(".")[0]')" = 22
test "$(/usr/bin/node -p 'require(process.argv[1]).version' "$old/.next/standalone/package.json")" = 0.1.0
curl --noproxy '*' -fsS --max-time 5 http://127.0.0.1:3000/api/health |
  /usr/bin/node -e 'process.exit(JSON.parse(require("node:fs").readFileSync(0, "utf8")).ok === true ? 0 : 1)'

for directory in "$HOME/.config/sisgerp" "$app" "$app/shared"; do
  test "$(realpath -m -- "$directory")" = "$directory"
  install -d -m 700 "$directory"
done
config="$HOME/.config/sisgerp/instance.conf"
envfile="$app/shared/.env.local"
expected=$(cat <<'CONF'
DOMAIN=olhodagua.sisgerp.com
APP_DIR=/home/sisgerp-olhodagua/apps/olhodagua
PUBLIC_ROOT=/home/sisgerp-olhodagua/htdocs/olhodagua.sisgerp.com
APP_USER=sisgerp-olhodagua
APP_GROUP=sisgerp-olhodagua
SERVICE_NAME=sisgerp.service
PORT=3000
REPO_URL=https://github.com/rayhenrique/sisgerpnew.git
ENV_FILE=/home/sisgerp-olhodagua/apps/olhodagua/shared/.env.local
KEEP_RELEASES=5
CONF
)
if [[ -e "$config" || -L "$config" ]]; then
  test -f "$config"
  test ! -L "$config"
  cmp -s "$config" <(printf '%s\n' "$expected")
else
  (set -o noclobber; printf '%s\n' "$expected" >"$config")
fi
if [[ -e "$envfile" || -L "$envfile" ]]; then
  test -f "$envfile"
  test ! -L "$envfile"
  cmp -s "$envfile" "$old/.env.local"
else
  (set -o noclobber; cat "$old/.env.local" >"$envfile")
fi
pid=$(systemctl show --property=MainPID --value sisgerp.service)
[[ "$pid" =~ ^[1-9][0-9]*$ ]]
/usr/bin/node - "$envfile" "/proc/$pid/environ" <<'NODE'
const { readFileSync } = require("node:fs");
const file = require("node:util").parseEnv(readFileSync(process.argv[2], "utf8"));
const actual = new Set(readFileSync(process.argv[3], "utf8").split("\0"));
const overridden = new Set(["HOSTNAME", "PORT", "NODE_ENV"]);
const consistent = ["NEXT_PUBLIC_SUPABASE_URL", "NEXT_PUBLIC_SUPABASE_ANON_KEY", "SUPABASE_SERVICE_ROLE_KEY"]
  .every((key) => file[key]) && Object.entries(file)
  .every(([key, value]) => overridden.has(key) || actual.has(key + "=" + value));
if (!consistent) {
  console.error("O dotenv do Node diverge do ambiente legado. Revise o arquivo sem imprimir valores.");
  process.exit(1);
}
NODE
bash "$ops/scripts/install-vps.sh"

(
  set -euo pipefail
  exec 9>>"$app/shared/operations.lock"
  flock -xn 9
  id=legacy-0.1.0-6a0671a
  sha=6a0671a34a3d92ecfaa7c86105aeda412f24365d
  fallback="$app/releases/$id"
  if [[ ! -e "$fallback" && ! -L "$fallback" ]]; then
    stage=$(mktemp -d "$app/releases/.legacy.XXXXXXXX")
    trap 'rm -rf --one-file-system -- "$stage"' EXIT
    cp -a "$old/.next/standalone/." "$stage/"
    for directory in .next .next/static public; do test ! -L "$stage/$directory"; done
    mkdir -p "$stage/.next/static" "$stage/public"
    cp -a "$old/.next/static/." "$stage/.next/static/"
    cp -a "$old/public/." "$stage/public/"
    find "$stage" -maxdepth 1 -name '.env*' \( -type f -o -type l \) -delete
    test -s "$stage/server.js"
    test ! -L "$stage/server.js"
    find "$stage/.next/static" -type f -print -quit | grep -q .
    printf '%s\n%s\n' 0.1.0 "$sha" >"$stage/release.meta"
    mv -T -- "$stage" "$fallback"
  fi
  test -d "$fallback"
  test ! -L "$fallback"
  test -s "$fallback/server.js"
  test ! -L "$fallback/server.js"
  for directory in .next .next/static public; do
    test -d "$fallback/$directory"
    test ! -L "$fallback/$directory"
  done
  find "$fallback/.next/static" -type f -print -quit | grep -q .
  test ! -L "$fallback/release.meta"
  cmp -s "$fallback/release.meta" <(printf '%s\n%s\n' 0.1.0 "$sha")
  if [[ -e "$app/current" || -L "$app/current" ]]; then
    test "$(readlink "$app/current")" = "releases/$id"
  else
    ln -s "releases/$id" "$app/current"
  fi
)
exit
```

Uma configuração ou um ambiente divergente interrompe a preparação. Revise a divergência antes de retomar. A etapa do fallback só reusa o artefato após verificar estrutura e metadados. Se `current` já apontar para outra versão, pare.

## 3. Adotar o layout e validar o fallback

No ambiente legado, valide primeiro se o arquivo existente usa dotenv do Node. Preserve o conteúdo e verifique as variáveis de aplicação no novo layout antes de mudar a versão. Como administrador, prepare o drop-in exclusivamente para `sisgerp.service`.

```bash
sudo -i
set -euo pipefail
install -d -m 755 /etc/systemd/system/sisgerp.service.d
drop=/etc/systemd/system/sisgerp.service.d/90-sisgerp-olhodagua-layout.conf
candidate=$(mktemp)
trap 'rm -f -- "$candidate"' EXIT
cat >"$candidate" <<'UNIT'
[Service]
User=sisgerp-olhodagua
Group=sisgerp-olhodagua
WorkingDirectory=/home/sisgerp-olhodagua/apps/olhodagua/current
EnvironmentFile=
Environment=HOSTNAME=127.0.0.1 PORT=3000 NODE_ENV=production
ExecStart=
ExecStart=/usr/bin/node --env-file=/home/sisgerp-olhodagua/apps/olhodagua/shared/.env.local server.js
UMask=0077
NoNewPrivileges=true
UNIT
if [[ -e "$drop" || -L "$drop" ]]; then
  test -f "$drop"
  test ! -L "$drop"
  cmp -s "$drop" "$candidate"
else
  (set -o noclobber; umask 022; cat "$candidate" >"$drop")
fi
visudo -f /etc/sudoers.d/sisgerp-olhodagua
# sisgerp-olhodagua ALL=(root) NOPASSWD: /usr/bin/systemctl restart sisgerp.service
systemctl daemon-reload
systemctl show -p User -p Group -p WorkingDirectory -p ExecStart -p EnvironmentFiles sisgerp.service
exit
```

Após revisar a configuração efetiva, reinicie a unit e confira o SHA, a versão e a saúde como usuário da instância. Se o processo esperado estiver indisponível, reverta o layout.

```bash
sudo systemctl restart sisgerp.service
sudo -iu sisgerp-olhodagua bash -c '
  for attempt in {1..12}; do
    if bash /home/sisgerp-olhodagua/sisgerp-adocao/scripts/status-vps.sh; then exit 0; fi
    (( attempt == 12 )) || sleep 2
  done
  exit 1
'
```

Valide também o site no navegador e no proxy antes de atualizar. O status deve exibir `0.1.0` e o SHA do fallback.

## 4. Atualizar para 1.0.1

Faça backup do banco. A migration `20261204184241_create_user_release_views.sql` é uma etapa separada. Confirme a compatibilidade de `0.1.0` com o estado do banco após a migration antes de autorizar recuperação automática. Valide o login e a confirmação de novidades após o deploy, pois o healthcheck não exercita essas operações.

```bash
sudo -iu sisgerp-olhodagua
(
  set -euo pipefail
  umask 077
  ops="$HOME/sisgerp-adocao"
  git -C "$ops" pull --ff-only origin main
  sha=$(git -C "$ops" rev-parse HEAD)
  test "$sha" = "$(git -C "$ops" rev-parse origin/main)"
  tools=$(mktemp -d)
  trap 'rm -rf -- "$tools"' EXIT
  git -C "$ops" archive "$sha" scripts | tar -xf - -C "$tools"
  # Após confirmar a compatibilidade do fallback, prefixe o deploy com:
  # SISGERP_RECOVER_RELEASE=legacy-0.1.0-6a0671a
  bash "$tools/scripts/deploy-vps.sh"
  bash "$tools/scripts/status-vps.sh"
)
exit
```

Para rollback após confirmar a compatibilidade do fallback, substitua o comando de deploy no bloco acima por `bash "$tools/scripts/rollback-vps.sh" legacy-0.1.0-6a0671a --db-compatible`.

## 5. Reverter o layout

Confirme a compatibilidade do build original com o banco atual. Fora de uma operação de deploy ou rollback, remova somente o drop-in criado neste roteiro. Se a regra de reinício foi incluída apenas para a adoção, retire essa linha com `visudo`.

```bash
sudo rm -- /etc/systemd/system/sisgerp.service.d/90-sisgerp-olhodagua-layout.conf
sudo visudo -f /etc/sudoers.d/sisgerp-olhodagua
sudo systemctl daemon-reload
sudo systemctl restart sisgerp.service
sudo systemctl is-active --quiet sisgerp.service
curl --noproxy '*' -fsS --retry 5 --retry-connrefused --retry-max-time 15 --max-time 3 http://127.0.0.1:3000/api/health |
  /usr/bin/node -e 'process.exit(JSON.parse(require("node:fs").readFileSync(0, "utf8")).ok === true ? 0 : 1)'
```

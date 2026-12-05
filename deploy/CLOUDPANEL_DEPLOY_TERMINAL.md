# Operação do SISGERP na VPS

## Instalação

Use Ubuntu, Node.js 22 disponível ao usuário e em `/usr/bin/node` para o serviço, Git, curl, sudo, iproute2, util-linux, tar e Systemd. Use um usuário e grupo por instância, uma porta loopback exclusiva e uma árvore fora da raiz pública e dos aliases do Nginx. O script requer 3 GiB livres em disco e 1,5 GiB entre memória e swap.

Como administrador, prepare o diretório privado.

```bash
sudo test ! -e /srv/sisgerp/erp && sudo test ! -L /srv/sisgerp/erp &&
  sudo install -d -m 700 -o sisgerp-erp -g sisgerp-erp /srv/sisgerp/erp
```

Como usuário da instância, mantenha um checkout de preparação separado do diretório gerenciado. Use `SISGERP_CONFIG=/caminho/arquivo.conf` para escolher outra configuração. A configuração é Bash confiável com modo 600. O ambiente usa dotenv do Node sem expansões de shell e com modo 600. Preencha os valores Supabase e de cron sem imprimi-los.

```bash
git clone --branch main --single-branch --no-tags https://github.com/rayhenrique/sisgerpnew.git "$HOME/sisgerp-preparo"
cd "$HOME/sisgerp-preparo"
install -d -m 700 "$HOME/.config/sisgerp"
test ! -e "$HOME/.config/sisgerp/instance.conf" &&
  install -m 600 deploy/sisgerp.instance.conf.example "$HOME/.config/sisgerp/instance.conf"
${EDITOR:-nano} "$HOME/.config/sisgerp/instance.conf"
bash scripts/install-vps.sh
${EDITOR:-nano} /srv/sisgerp/erp/shared/.env.local
```

A unit candidata serve como referência. Escreva a unit com os parâmetros revisados em área administrada por root. O Node lê o ambiente como usuário da instância. Conceda somente o restart da unit exata.

```bash
sudo -i
set -e
test "$(runuser -u sisgerp-erp -- /usr/bin/node -p 'process.versions.node.split(".")[0]')" = 22
test "$(systemctl show --property=LoadState --value sisgerp-erp.service)" = not-found
(
  set -o noclobber
  umask 022
  cat >/etc/systemd/system/sisgerp-erp.service <<'UNIT'
[Unit]
Description=SISGERP
After=network.target

[Service]
Type=simple
User=sisgerp-erp
Group=sisgerp-erp
WorkingDirectory=/srv/sisgerp/erp/current
Environment=HOSTNAME=127.0.0.1 PORT=3100 NODE_ENV=production
ExecStart=/usr/bin/node --env-file=/srv/sisgerp/erp/shared/.env.local server.js
Restart=on-failure
RestartSec=3
TimeoutStopSec=20
KillSignal=SIGINT
UMask=0077
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
UNIT
)
visudo -f /etc/sudoers.d/sisgerp-erp
# sisgerp-erp ALL=(root) NOPASSWD: /usr/bin/systemctl restart sisgerp-erp.service
systemctl daemon-reload
systemctl enable sisgerp-erp.service
exit
```

Configure o proxy para a porta da instância. Faça a primeira ativação como usuário do site.

## Atualização e status

Atualize o checkout de preparação e execute uma cópia temporária dos scripts de um único commit. O checkout gerenciado em `repo/` recebe o pull dentro do lock da instância.

```bash
(
  set -euo pipefail
  umask 077
  ops="$HOME/sisgerp-preparo"
  git -C "$ops" switch main
  git -C "$ops" pull --ff-only origin main
  sha=$(git -C "$ops" rev-parse HEAD)
  test "$sha" = "$(git -C "$ops" rev-parse origin/main)"
  tools=$(mktemp -d)
  trap 'rm -rf -- "$tools"' EXIT
  git -C "$ops" archive "$sha" scripts | tar -xf - -C "$tools"
  bash "$tools/scripts/deploy-vps.sh"
  bash "$tools/scripts/status-vps.sh"
)
```

O deploy valida a versão, monta o standalone isolado, alterna `current` e confirma o PID, o diretório ativo, a porta e o HTTP/JSON. A retenção preserva os artefatos ativo e anterior após a confirmação. Os logs operacionais ficam em `logs/operations.log`. Para diagnosticar um build, reproduza-o em checkout isolado. A equipe aplica migrations separadamente.

## Rollback

Verifique a compatibilidade do artefato com o banco. No bloco anterior, substitua a chamada de deploy por `bash "$tools/scripts/rollback-vps.sh" previous` ou pelo identificador exato. O comando pede confirmação no terminal. Use `--db-compatible` quando a confirmação do destino já tiver sido feita.

Para autorizar recuperação automática do artefato **ativo** em uma operação, confirme sua compatibilidade com o banco e prefixe a chamada com `SISGERP_RECOVER_RELEASE=ID_ATIVO`. Uma falha retorna código diferente de zero mesmo se o artefato anterior voltar a responder. Se a saúde continuar indisponível, confira `journalctl -u NOME.service` como administrador.

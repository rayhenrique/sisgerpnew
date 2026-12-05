# Instalar uma instância nova

Cada município usa um projeto Supabase, usuário Linux, domínio, porta loopback, unit e diretório próprios. Use Ubuntu com CloudPanel, Git, Node.js 22 no PATH do usuário e em `/usr/bin/node`, npm, Systemd, sudo/visudo, curl, tar, iproute2 e util-linux. Reserve 3 GiB de disco e 1,5 GiB de memória mais swap.

## Preparar infraestrutura

1. Aponte os registros DNS do domínio à VPS. No CloudPanel, crie um site Node.js e um usuário dedicado, com porta interna exclusiva. Emita o certificado TLS e mantenha o proxy do site em `http://127.0.0.1:PORTA`. O Systemd inicia a aplicação.
2. Crie um projeto Supabase exclusivo. Execute o [bootstrap](SUPABASE_BOOTSTRAP.md), prepare o administrador inicial e mantenha as chaves no gerenciador de segredos do município.
3. Como usuário dedicado, confira `stat -c '%a %n' "$HOME"`. Se o CloudPanel criou o HOME com modo `770`, execute `chmod go-w -- "$HOME"` e confira `750`. Isso retira apenas a escrita do grupo e de outros usuários. A instalação recusa um HOME gravável por terceiros.
4. Use uma cópia revisada da `main` no usuário do site, fora da raiz pública. Compare o SHA com o da entrega aprovada.

```bash
git clone --branch main --single-branch --no-tags https://github.com/rayhenrique/sisgerpnew.git "$HOME/sisgerp-preparo"
cd "$HOME/sisgerp-preparo"
git rev-parse HEAD
bash scripts/setup-instance.sh --dry-run
bash scripts/setup-instance.sh
```

O dry-run valida o plano sem criar arquivos nem pedir segredos. A preparação pede as chaves sem eco e grava os arquivos com modo 600. Repita o comando para retomar falhas. A etapa preserva configurações e credenciais já salvas.

## Etapa administrativa

Um administrador independente deve obter o helper e o template diretamente de um artefato revisado do SHA aprovado. Em uma estação confiável, exporte os dois arquivos e confirme o checksum por canal administrativo separado.

```bash
git archive --format=tar "$SHA_APROVADO" scripts/setup-instance-admin.sh deploy/sisgerp.service >sisgerp-admin.tar
sha256sum sisgerp-admin.tar
```

Como administrador da VPS, verifique o checksum e extraia os arquivos em um diretório exclusivo sob `/root`, com modo 700 e propriedade de root. Execute com ambiente limpo, usando os cinco argumentos exibidos na etapa do usuário. Abaixo, o exemplo usa Santa Aurora.

```bash
/usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin /bin/bash \
  /root/sisgerp-admin/scripts/setup-instance-admin.sh --dry-run \
  santa-aurora santa-aurora.exemplo.org sisgerp-aurora sisgerp-aurora 3101
```

Após revisar o plano, execute o mesmo comando sem `--dry-run` e confirme o nome da unit. O helper valida colisões, instala a unit e autoriza somente o restart exato via sudoers. O administrador usa exclusivamente a cópia protegida. O template candidato do usuário serve para conferência.

## Primeiro deploy e homologação

Volte ao usuário dedicado. No checkout de preparação, execute:

```bash
bash scripts/setup-instance.sh --deploy
"$HOME/.local/bin/sisgerp-status"
```

O instalador acrescenta o PATH ao primeiro arquivo de login Bash existente (`~/.bash_profile`, `~/.bash_login` ou `~/.profile`), ou cria `~/.profile` se nenhum existir. Abra uma nova sessão SSH e execute `command -v sisgerp-status` e `sisgerp-status`. Se o perfil for um link, estiver gravável por terceiros ou sair antes do bloco adicionado, revise-o manualmente para carregar `$HOME/.local/bin` com segurança.

Confirme o hostname mostrado para o projeto Supabase já inicializado e as migrations no SHA do primeiro deploy. Confira versão, SHA, healthcheck e HTTPS pelo domínio. Teste login administrativo, operações financeiras com dados de homologação, relatórios e o estado dos módulos opcionais. Use as confirmações do [guia de atualização](ATUALIZACAO.md).

## Três exemplos independentes

| Município fictício | Domínio | Usuário e grupo | Porta | Unit |
| --- | --- | --- | --- | --- |
| Santa Aurora | `santa-aurora.exemplo.org` | `sisgerp-aurora` | 3101 | `sisgerp-santa-aurora.service` |
| Serra Clara | `serra-clara.exemplo.org` | `sisgerp-serra` | 3102 | `sisgerp-serra-clara.service` |
| Lago Verde | `lago-verde.exemplo.org` | `sisgerp-lago` | 3103 | `sisgerp-lago-verde.service` |

Para cada linha, informe o identificador usado na unit, configure uma URL e chaves de um Supabase próprio e use a mesma `main`. Exemplos de projetos distintos: `projeto-aurora.supabase.co`, `projeto-serra.supabase.co` e `projeto-lago.supabase.co`. Os três hostnames são ilustrativos.

```text
~/.config/sisgerp/instance.conf
~/.local/bin/sisgerp-*
~/htdocs/<domínio>/                  raiz do CloudPanel
~/.local/share/sisgerp/<município>/   instância privada, modo 700
  repo/
  shared/.env.local
  releases/
  current -> releases/<artefato>
  previous -> releases/<artefato>
  logs/operations.log
/etc/systemd/system/sisgerp-<município>.service
/etc/sudoers.d/sisgerp-<município>
```

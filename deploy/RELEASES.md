# Releases e novidades do SISGERP

## Configuração inicial

1. No GitHub, configure `RELEASE_PLEASE_TOKEN` em **Settings → Secrets and variables → Actions**. Use um token fine-grained dedicado, limitado a este repositório, com permissões de leitura/escrita em Contents, Pull requests e Issues. Ações da automação precisam disparar o CI do PR. Um PR aberto com o `GITHUB_TOKEN` padrão não dispara esse fluxo.
2. Proteja `main` com revisão obrigatória e o check **Versões, notas e confirmações**. Exija que o PR esteja atualizado em relação à base, bloqueie pushes diretos e configure squash com o título do PR como assunto do commit. Proteja as tags `v*` contra alterações e exclusões, mantendo a criação disponível à automação.
3. Valide a migration `20261204184241_create_user_release_views.sql` em homologação e aplique-a em produção pelo processo existente antes de implantar a primeira release. A API usa as variáveis Supabase já previstas no projeto, incluindo `SUPABASE_SERVICE_ROLE_KEY` somente no servidor.

O repositório remoto verificado tinha `package.json` em `0.1.0` e zero tags ou GitHub Releases. A versão `1.0.0` é o ponto de partida. O `bootstrap-sha` delimita o histórico anterior e o primeiro PR com `feat:` após esse limite gera uma release minor. Faça o squash da implantação deste módulo com título `feat: adiciona versionamento e novidades do sistema`.

## Preparar e publicar

- Em cada PR com efeito perceptível, acrescente uma entrada em [releases/pending.json](../releases/pending.json). Use a categoria `funcionalidades`, `melhorias` ou `correções` e uma frase em português-BR de até 200 caracteres. Revise os textos para retirar detalhes sensíveis e internos antes do merge.
- O Release Please prepara um PR com `package.json`, lockfile, manifesto e changelog técnico. O workflow transfere as pendências da base para [releases/published.json](../releases/published.json) sob a nova versão. Releases sem pendências ficam apenas no changelog técnico.
- Revise e faça merge do PR de release após o check passar. O workflow publica a tag `vX.Y.Z` e a GitHub Release. Em caso de falha recuperável, rode novamente o workflow em `main`.
- O catálogo é empacotado com o build. Um novo usuário recebe as releases disponíveis ainda não confirmadas em um único modal. Fechar sem confirmar permite continuar a sessão e ver as novidades novamente no próximo acesso.

## Implantar o commit publicado

**VPS com systemd.** Execute `bash scripts/deploy-vps.sh vX.Y.Z` a partir da versão atualizada do script. Configure o GitHub CLI com acesso de leitura ao repositório e a origem Git com acesso à mesma origem. O script verifica publicação, tag, SHA e versão antes de executar o build standalone e atualizar o link `current`. Para voltar a uma release anterior, selecione o artefato que já foi implantado ou rode o script com a tag anterior. Preserve a tabela de confirmações durante o rollback.

**CloudPanel.** Use o processo atual de build e restart com checkout no SHA da tag publicada e execute `npm run releases:check` após instalar as dependências. Desative o deploy automático da branch quando a configuração só aceitar a ponta de `main`.

**Vercel.** O deploy automático de `main` está desativado em `vercel.json`. Confira a Production Branch e desligue a promoção automática se o projeto usar outra branch. Crie um deployment a partir do SHA da tag publicada e confira o commit antes de promovê-lo. Para deploy via CLI, use um checkout limpo da tag, valide a GitHub Release, o SHA e a versão com os [comandos do fluxo via terminal](CLOUDPANEL_DEPLOY_TERMINAL.md#81-atualização-padrão-recomendado) até `npm run releases:check`. Em seguida, execute `vercel --prod` no projeto vinculado. Mantenha os crons e as variáveis atuais.

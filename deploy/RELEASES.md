# Versionamento e novidades do SISGERP

## Preparar uma entrega

1. Trabalhe diretamente na branch `main` e agrupe mudanças relacionadas em uma versão.
2. Para atualizar os dois manifestos em uma operação, use `npm version X.Y.Z --no-git-tag-version` (substitua `X.Y.Z` pela versão escolhida). Use PATCH para correções e mudanças compatíveis sem novas funcionalidades, MINOR para funcionalidades compatíveis e MAJOR para mudanças incompatíveis.
3. Acrescente a nova versão no início de [CHANGELOG.md](../CHANGELOG.md), acima das versões anteriores. Preserve as seções já implantadas. A baseline deste fluxo é `1.0.0` e já inclui a primeira novidade.
4. Execute `npm run releases:check`, `npm test` e `npm run build`. Com autorização, faça um commit no padrão Conventional Commits e envie a `main`. A CI valida a entrega após o push, e o build valida novamente antes de gerar o catálogo.

## Formato do changelog

Use o título `# Changelog`, cabeçalhos `## X.Y.Z` em ordem decrescente e pelo menos uma seção por versão. Inclua apenas seções preenchidas. Cada item começa com `- ` e ocupa uma linha.

- `### Funcionalidades`, `### Melhorias` e `### Correções` aparecem no histórico e no modal. Escreva frases de até 200 caracteres, em português-BR e com linguagem simples.
- `### Interno` registra manutenção e mudanças técnicas. O build deixa esses itens fora do catálogo. Uma versão exclusivamente interna fica fora do histórico e das notificações.
- Revise o changelog para que ele não contenha credenciais, dados pessoais ou outros detalhes sensíveis.

O build gera o catálogo apenas com as novidades visíveis. Em desenvolvimento, rode `npm run releases:generate` para atualizar o catálogo após editar o changelog. As versões não confirmadas aparecem juntas no primeiro acesso autenticado após a implantação. Fechar o modal permite continuar e ver as novidades no próximo acesso. O botão **Entendi, continuar** registra a confirmação por usuário.

## Implantar

- **VPS com systemd.** Execute `bash scripts/deploy-vps.sh`. O script atualiza `main` com `git pull --ff-only origin main`, instala as dependências, gera o build e reinicia o serviço. A instalação mantém o build standalone e o link `current`.
- **CloudPanel.** Siga o [procedimento pelo terminal](CLOUDPANEL_DEPLOY_TERMINAL.md#8-atualizar-o-sistema-deploy-de-nova-versão) para atualizar `main`, compilar e reiniciar.
- **Vercel.** Use `main` como branch de produção e o comando `npm run build` do projeto. Mantenha os crons e variáveis atuais.

A configuração inicial do módulo de novidades exige que a migration `20261204184241_create_user_release_views.sql` já esteja aplicada no ambiente e que `SUPABASE_SERVICE_ROLE_KEY` esteja disponível apenas no servidor. Em um rollback, reaproveite o artefato implantado da versão anterior e preserve a tabela de confirmações. O catálogo do artefato limita as novidades à versão em execução.

Ao adotar este fluxo em uma VPS que ainda contém o script anterior, atualize primeiro o checkout do servidor com `git switch main` e `git pull --ff-only origin main`. Depois execute a versão atualizada de `scripts/deploy-vps.sh`.

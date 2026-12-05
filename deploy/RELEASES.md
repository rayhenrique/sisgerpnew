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

Para VPS, siga o [guia operacional](CLOUDPANEL_DEPLOY_TERMINAL.md). O checkout da `main` fica separado dos artefatos ativos. Para Vercel, mantenha a `main` como branch de produção e use `npm run build`.

A migration de confirmações é aplicada separadamente da implantação. Preserve a tabela de confirmações ao voltar a um artefato anterior. O catálogo do artefato limita as novidades à versão em execução.

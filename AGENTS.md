# Instruções do SISGERP

- Use Conventional Commits. Use `feat` para funcionalidades, `fix` para correções e tipos como `chore`, `ci` e `docs` para trabalho interno.
- Trabalhe diretamente na `main`.
- O controle de versionamento é obrigatório para todas as implementações do SISGERP, mesmo quando o pedido não o menciona. Toda entrega destinada à produção deve respeitar SemVer, sincronizar `package.json` e `package-lock.json` e atualizar o `CHANGELOG.md`.
- Use PATCH para correções e mudanças compatíveis sem novas funcionalidades, MINOR para funcionalidades compatíveis e MAJOR para mudanças incompatíveis.
- Agrupe mudanças relacionadas em uma única versão e preserve as seções de versões já implantadas.
- Use `CHANGELOG.md` como fonte única das novidades. Registre cada item em `Funcionalidades`, `Melhorias`, `Correções` ou `Interno`. Escreva em português-BR, com linguagem clara para o usuário final, sem informações sensíveis e com até 200 caracteres por item.
- Garanta que `Funcionalidades`, `Melhorias` e `Correções` apareçam no modal de novidades e no histórico de versões. Mantenha `Interno` fora dessas duas superfícies e preserve a confirmação de leitura por usuário.
- Preserve a infraestrutura de versionamento existente e execute `releases:check` antes de cada publicação. Atualize `docs/ROADMAP.md` quando aplicável.
- Execute commit ou push somente com autorização.
- Em VPS, siga o fluxo de instalação e operação do Systemd. Preserve cada instância, use seu usuário dedicado e aplique migrations separadamente.
- Preserve as funcionalidades existentes e limite as alterações ao escopo solicitado.

O fluxo de release e deploy está em [deploy/RELEASES.md](deploy/RELEASES.md).

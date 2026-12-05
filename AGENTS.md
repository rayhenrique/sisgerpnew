# Instruções do SISGERP

- Use Conventional Commits. Use `feat` para funcionalidades, `fix` para correções e tipos como `chore`, `ci` e `docs` para trabalho interno.
- Trabalhe diretamente na `main`.
- Toda entrega destinada à produção deve atualizar a versão SemVer em `package.json` e `package-lock.json` e acrescentar sua seção em `CHANGELOG.md`.
- Use PATCH para correções e mudanças compatíveis sem novas funcionalidades, MINOR para funcionalidades compatíveis e MAJOR para mudanças incompatíveis.
- Agrupe mudanças relacionadas em uma única versão e preserve as seções de versões já implantadas.
- Escreva novidades em português-BR, com linguagem simples e sem informações sensíveis. Registre mudanças exclusivamente internas na seção `Interno`, cujos itens ficam fora do modal e do histórico.
- Execute commit ou push somente com autorização.
- Em VPS, siga o fluxo de instalação e operação do Systemd. Preserve cada instância, use seu usuário dedicado e aplique migrations separadamente.
- Preserve as funcionalidades existentes e limite as alterações ao escopo solicitado.

O fluxo de release e deploy está em [deploy/RELEASES.md](deploy/RELEASES.md).

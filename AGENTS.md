# Instruções do SISGERP

- Use Conventional Commits. Use `feat` para funcionalidades, `fix` para correções e tipos como `chore`, `ci` e `docs` para trabalho interno.
- O Release Please é responsável pelo versionamento oficial. O bootstrap autorizado é a única exceção à regra de não incrementar versões manualmente.
- Toda mudança perceptível ao usuário deve acrescentar uma entrada em `releases/pending.json`, em português-BR, com texto curto e sem detalhes sensíveis ou termos técnicos desnecessários.
- Alterações exclusivamente internas não devem gerar notas nem notificações para usuários.
- Preserve as funcionalidades existentes e limite as alterações ao escopo solicitado.

O fluxo de release e deploy está em [deploy/RELEASES.md](deploy/RELEASES.md).

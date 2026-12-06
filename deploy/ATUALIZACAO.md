# Atualizar o SISGERP

Desde a 1.2.0, o update verifica antes do build o HOME e o perfil de login selecionado pelo Bash (.bash_profile, .bash_login e .profile, nessa ordem). Corrija a escrita de grupo e outros com `chmod go-w -- "$HOME"` ou `chmod go-w -- "$HOME/.bash_profile"`, conforme o caminho apontado e se ele pertencer ao usuário da instância. A verificação também recusa links e arquivos de outro proprietário. Na primeira atualização a partir da 1.1.0, instale os comandos do SHA aprovado pelo [guia de adoção](ADOCAO_OLHO_DAGUA.md) para que a verificação rode já nesse update.

Os comandos usam `~/.config/sisgerp/instance.conf` ou `SISGERP_CONFIG` e rodam como usuário dedicado.

```bash
sisgerp-status
sisgerp-update
sisgerp-status
```

1. O update mantém o lock da instância e atualiza a `main` por fast-forward. Compare a versão, o SHA completo e a lista de migrations SQL adicionadas, alteradas ou removidas entre o artefato ativo e o candidato. O primeiro deploy compara com uma árvore vazia. Se o SHA do artefato não estiver no histórico, recupere a referência revisada antes de continuar.
2. Se houver diferenças, cancele com Enter. Revise as migrations no SHA exibido e aplique manualmente o SQL aprovado no projeto municipal. Trate exclusões e divergências de histórico explicitamente. Num projeto novo, use o [baseline](SUPABASE_BOOTSTRAP.md). Após verificar a aplicação, repita o update e digite `MIGRATIONS APLICADAS <SHA> <HOST-SUPABASE>`. A declaração fica no log e expira ao finalizar a execução. Um SHA diferente exige nova revisão. Os scripts não consultam nem aplicam SQL.
3. Digite `ATUALIZAR <versão> <SHA>`. Só informe `RECUPERAR <SHA-ativo>` se o banco atual for compatível com o artefato ativo. Enter deixa a recuperação automática desativada. Versões anteriores à 1.0.5 são bloqueadas pelo fluxo normal.
4. Confirme status, login e fluxos financeiros. O build e os comandos operacionais são exportados do commit confirmado. O pacote de comandos só é trocado após ativação saudável. Se essa troca falhar, confira o status e reinstale os comandos de um checkout revisado do SHA ativo com `bash scripts/install-vps-commands.sh`.

Se houver falha, siga [recuperação e diagnóstico](RECUPERACAO.md). A operação preserva o build isolado, a troca atômica, o healthcheck e a retenção.

# SIS-004.3 — Segurança do acesso a dados

## Aplicação por município

Mantenha backup e Painel do Gestor suspensos conforme a configuração vigente. Em homologação, use um projeto descartável, sem dados reais. Confira grants, políticas, buckets, perfis ativos e a possibilidade de criar administradores pelo fluxo existente.

A migration [20261205120000_restrict_sensitive_access.sql](../supabase/migrations/20261205120000_restrict_sensitive_access.sql) é transacional. Ela restringe a edição do próprio perfil a `name`, adiciona checagem de perfil ativo às políticas existentes e reserva dados de relatórios e backup aos serviços do servidor. Restringe acesso direto aos buckets de backup e relatórios e torna ambos privados. Não remove registros ou objetos.

Planeje uma janela de manutenção. Interrompa o tráfego, aplique a migration após as anteriores e inicie o aplicativo 1.0.5 antes de reabrir o acesso. A 1.0.4 já usa o servidor para administrar perfis e relatórios, mas ainda assina caminhos legados sem checar a origem e aceita perfil ausente em algumas APIs. Use a 1.0.4 somente como recuperação com tráfego bloqueado. Preserve os grants restritos e corrija por nova migration, caso necessário. Se o SQL falhar durante a transação, PostgreSQL reverte o conjunto. Arquivos antigos atribuídos a outra conta devem ser reprocessados pelo usuário; a atualização não exclui os objetos.

Links já emitidos podem permanecer válidos até o vencimento. O nível de acesso efetivo das credenciais privilegiadas e o consumo por integrações externas devem ser levantados antes da janela. A migration preserva a política financeira dos usuários ativos e não substitui uma trilha transacional de auditoria.

## Aplicação manual e registro

1. Com a manutenção ativa, confirme o projeto do município no SQL Editor e preserve um backup verificável e o inventário de schema, RLS e grants. Confira se `sisgerp_private` está fora dos esquemas expostos. Consulte o histórico com `supabase migration list --remote` em um checkout vinculado explicitamente ao projeto. Compare as versões registradas com o esquema real. A ausência de `legacy_users` é suportada, e a contenção que permite editar somente `profiles.name` deve permanecer.
2. Execute o arquivo inteiro no SQL Editor como o papel administrativo confiável que pode alterar as tabelas e políticas do Storage. O executor se torna o proprietário de `sisgerp_private.has_active_profile()` e precisa ignorar a RLS de `profiles`. Confirme o `COMMIT`, as políticas novas, o proprietário, o `search_path` vazio, as ACLs efetivas e os buckets privados. Em caso de erro, a transação é revertida. Corrija o pré-requisito apontado antes de tentar novamente.
3. Só depois de verificar que esta versão exata do SQL foi aplicada, registre **apenas** a versão `20261205120000` com `supabase migration repair 20261205120000 --status applied --remote` e confira com `supabase migration list --remote`. O comando de reparo altera somente o histórico. Se o registro já existir, confira a aplicação e pare. Preserve divergências históricas para reconciliação separada. Não execute `db push` para forçar o alinhamento nem marque migrations históricas como aplicadas por suposição.

## Inventário e resposta separada

- `referencia/127_0_0_1.sql` foi retirado da árvore de trabalho. O histórico ainda contém dados financeiros, registros de sessão e hashes legados.
- As capturas e o HTML em `referencia/` devem ser revisados visualmente por dados pessoais ou operacionais. `referencia/supabase.txt`, os SQL históricos de seed/bootstrap e a documentação de implantação são itens de revisão. Os modelos de ambiente versionados têm valores de exemplo.
- A CI bloqueia extensões de dumps e SQL fora dos caminhos de migrations, testes e validação existentes. Dumps reais, inclusive com extensões alternativas, devem ficar em armazenamento restrito fora do repositório.

Antes de qualquer reescrita, inventarie clones, forks, artefatos e acessos ao repositório e preserve evidências em local restrito. Invalide sessões legadas ainda aceitas, redefina senhas afetadas ou reutilizadas e rotacione apenas credenciais efetivamente expostas, com coordenação por município. Prepare separadamente a limpeza de histórico, a substituição de clones e a remoção de cache e artefatos, com autorização específica.

## Homologação

Rode `psql -X -v ON_ERROR_STOP=1 -v include_legacy=false -f supabase/tests/restrict_sensitive_access.sql` em um PostgreSQL vazio e descartável. Repita em outro cluster vazio com `-v include_legacy=true`. Para o teste HTTP com JWT real, configure uma instância Supabase local com a migration e um SISGERP local apontando para ela. Use `SISGERP_TEST_SUPABASE_URL`, `SISGERP_TEST_ANON_KEY`, `SISGERP_TEST_SERVICE_KEY` e `SISGERP_TEST_APP_URL` e execute `node supabase/tests/security-local.mjs`. Use somente serviços em loopback. O script cria usuários temporários.

Antes de liberar a instância, repita login e administração, criação/edição/exclusão de receitas e despesas por usuários autorizados, geração, download e reprocessamento de relatórios, e as verificações de backup suspenso.

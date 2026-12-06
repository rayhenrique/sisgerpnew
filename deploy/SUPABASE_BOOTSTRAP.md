# Bootstrap em projeto Supabase novo

Este procedimento é reservado a um projeto próprio do município, com Auth e Storage gerenciados e sem tabelas ou views em `public`, sem usuários no Auth e sem os buckets do SISGERP. Em instalações existentes, use [Atualização](ATUALIZACAO.md). Confira o hostname e o projeto no dashboard antes de executar qualquer SQL.

1. No checkout da entrega aprovada, gere o SQL e a lista de migrations efetivamente incorporadas.

   ```bash
   node scripts/supabase-bootstrap.mjs > /tmp/sisgerp-bootstrap.sql
   node scripts/supabase-bootstrap.mjs --versions
   ```

2. No SQL Editor do projeto correto, leia e execute o SQL inteiro em uma única execução. A transação inclui o esquema, Auth, Storage, RLS e as correções da 1.0.5. O gerador reutiliza as migrations revisadas e inclui grants explícitos para projetos sem grants padrão. Os buckets `backups` e `report-files` são privados. O bootstrap também inclui a auditoria financeira e as funções de consulta de [Saldos por Fonte](../docs/SALDOS_POR_FONTE.md). O Plano de Ação sai desabilitado e pode ser ativado conforme o [guia do módulo](../docs/PLANO_DE_ACAO.md). Mantenha `sisgerp_private` fora dos schemas expostos.
3. O baseline omite `0002` (seed legado), `0006` (promoção vinculada a uma conta histórica) e `0014` (importação legada opcional). A omissão é intencional e deve constar no registro do município. Não marque essas três versões como aplicadas. Após verificar o COMMIT, registre cada versão enumerada pelo gerador como aplicada usando `supabase migration repair <versão> --status applied --remote`, com o alvo correto e CLI compatível. Se usar uma CLI anterior, confira a flag de projeto vinculado em `--help`. Preserve o registro do SHA e da lista executada. Utilize aplicação manual para migrations futuras, pois um push indiscriminado tentaria reaplicar itens omitidos.
4. Desabilite cadastro público no Supabase Auth. No dashboard, crie ou convide um usuário administrativo nominal, confirme sua identidade e copie o UUID pelo dashboard. No SQL Editor, confirme que a consulta abaixo retorna exatamente o perfil esperado antes de promover. Substitua o único placeholder. Nunca use um usuário seed, uma senha compartilhada ou a chave de serviço no navegador.

   ```sql
   select id, role, active from public.profiles
   where id = '<UUID confirmado no Auth>'::uuid;

   update public.profiles
   set role = 'superadmin'
   where id = '<UUID confirmado no Auth>'::uuid and active is true
   returning id, role, active;
   ```

5. Confira as 17 tabelas públicas esperadas, RLS habilitada, os grants de `profiles` (edição direta só de `name`), os dois buckets privados e o administrador ativo. Teste autenticação e a criação de um operador pelo fluxo administrativo antes da liberação. Guarde a chave de serviço somente no ambiente privado da instância. O instalador pede confirmação vinculada ao hostname e, no primeiro deploy, a confirmação de migrations vinculada também ao SHA.

O teste PostgreSQL descartável fornece stubs das tabelas gerenciadas. Auth, JWT, Data API e Storage reais exigem homologação no Supabase descartável. [Histórico de migrations Supabase](https://supabase.com/docs/guides/deployment/database-migrations)

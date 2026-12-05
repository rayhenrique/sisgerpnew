# Auditoria financeira transacional

A migration [20261205130000_financial_audit.sql](../supabase/migrations/20261205130000_financial_audit.sql) exige a proteção de acesso da 1.0.5. Os triggers gravam as versões anterior e posterior na mesma transação de receitas, despesas, categorias e classificações. A falha de auditoria cancela a operação inteira. Os valores monetários permanecem numéricos no PostgreSQL.

A trilha distingue `legacy` (pré-migration), `trigger` (banco) e `application` (eventos administrativos do serviço). A autoria humana exige a sessão do PostgREST (`authenticator`) usando o papel `authenticated` e o UUID do JWT validado pelo Supabase. Uma sessão SQL com troca de papel não certifica esse UUID. Para credenciais de serviço ou SQL administrativo, a trilha registra os papéis de execução e de sessão, com UUID nulo. Uma integração que precise de autor humano deve escrever com o JWT do usuário, respeitando a RLS. A autoria do trigger permanece no histórico mesmo se o cadastro for excluído. Registros legados são mantidos e não recebem autoria inferida.

O cliente só lê a auditoria quando é administrador ativo. O serviço pode acrescentar eventos administrativos, com acesso por coluna, e não consegue forjar eventos dos quatro cadastros auditados ou editar/apagar a trilha. A restauração não reimporta `audit_logs`. O módulo de backup continua suspenso. O proprietário e papéis de administração do banco permanecem uma fronteira de confiança.

## Implantação e recuperação

1. Confirme o projeto do município, os backups independentes e a aplicação da migration `20261205120000`. Confirme também se existem automações com acesso direto a `audit_logs`. Prepare uma janela: os DDLs adquirem locks, e as gravações passam a depender do sucesso da auditoria.
2. Mantenha a instância em manutenção e aplique manualmente a migration integral no SQL Editor, como papel confiável que pode ignorar a RLS de `audit_logs`. Verifique o COMMIT, os privilégios efetivos e os triggers. Registre somente esta versão no histórico, conforme o [procedimento manual](SEGURANCA_1_0_5.md#aplicação-manual-e-registro). O bootstrap de projetos novos já inclui a migration.
3. Inicie a aplicação 1.0.7 só depois da migration. Verifique como administrador a consulta do histórico e, em homologação, um ciclo de criação, alteração e exclusão com rastros antes/depois. Confirme que o operador não lê nem insere logs diretamente, que os saldos permanecem coerentes e que as flags operacionais seguem configuradas.
4. Se a aplicação falhar, mantenha os triggers e os grants. A 1.0.6 pode voltar a operar com a migration: suas tentativas antigas de gravação direta são rejeitadas e descartadas pela aplicação, e os triggers continuam registrando uma vez. A interface antiga pode omitir origem e autoria do banco. Se o SQL falhar antes do COMMIT, confirme o rollback e mantenha a liberação suspensa. Para corrigir a migration já aplicada, use uma nova migration e preserve a trilha coletada.


## Consultas de pré e pós-validação

Execute como administrador no SQL Editor do município. Mantenha o site em manutenção e pause integrações, jobs e outros escritores que acessam Supabase diretamente. O bloqueio no CloudPanel não interrompe a Data API. Guarde os resultados no registro da janela.

### Pré-validação

```sql
select current_user, session_user, to_regnamespace('sisgerp_private') as schema_privado,
       to_regclass('public.audit_logs_id_seq') as sequencia;
select rolname, rolcanlogin, rolsuper, rolbypassrls,
       pg_has_role(oid, 'authenticated', 'MEMBER') as membro_authenticated
from pg_roles where rolname in ('authenticator','anon','authenticated','service_role');
select c.relname, pg_get_userbyid(c.relowner) as dono, c.relrowsecurity, c.relforcerowsecurity
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind in ('r','p') order by c.relname;
select table_name, constraint_name, delete_rule
from information_schema.referential_constraints rc
join information_schema.table_constraints tc using (constraint_catalog, constraint_schema, constraint_name)
where tc.table_schema = 'public' and tc.table_name in ('revenues','expenses','categories','audit_logs')
order by 1,2;
```

Confirme as 14 tabelas conhecidas, a RLS de `audit_logs`, a aplicação de `20261205120000`, o schema privado fora da Data API e o papel `authenticator` usado pelo PostgREST. O executor precisa ter INSERT, acesso à sequência e dispensar a RLS de auditoria. Se houver divergência no histórico, verifique o esquema instalado antes de registrar qualquer versão.

### Conferência de preservação antes e depois

Execute a mesma consulta antes da migration e depois do COMMIT, ainda sem escritores. Compare contagem e impressão digital por bloco. A consulta ignora somente as novas colunas da auditoria e o histórico criado após a migration.

```sql
with linhas as (
  select 'receitas' as origem, id, to_jsonb(r) as corpo from public.revenues r
  union all select 'despesas', id, to_jsonb(d) from public.expenses d
  union all
  select 'auditoria legada', id,
         to_jsonb(l) - array['source','actor_id','actor_db_role','actor_session_role']
    from public.audit_logs l
   where coalesce(to_jsonb(l)->>'source', 'legacy') = 'legacy'
)
select origem, id / 10000 as bloco, count(*) as linhas,
       md5(string_agg(md5(corpo::text), '' order by id)) as impressao
from linhas group by 1,2 order by 1,2;
```

### Pós-validação

```sql
select tgrelid::regclass as tabela, tgname, tgenabled
from pg_trigger
where tgfoid = 'sisgerp_private.log_financial_change()'::regprocedure
order by 1,2;

select pg_get_userbyid(proowner) as dono, prosecdef, proconfig,
       has_function_privilege('anon', oid, 'EXECUTE') as anon_exec,
       has_function_privilege('authenticated', oid, 'EXECUTE') as auth_exec,
       has_function_privilege('service_role', oid, 'EXECUTE') as service_exec,
       has_function_privilege('authenticator', oid, 'EXECUTE') as gateway_exec
from pg_proc where oid = 'sisgerp_private.log_financial_change()'::regprocedure;

select r.rolname, a.attname,
       has_column_privilege(r.oid, a.attrelid, a.attnum, 'SELECT') as ler,
       has_column_privilege(r.oid, a.attrelid, a.attnum, 'INSERT') as inserir,
       has_column_privilege(r.oid, a.attrelid, a.attnum, 'UPDATE') as alterar,
       has_table_privilege(r.oid, a.attrelid, 'DELETE,TRUNCATE') as apagar
from pg_roles r cross join pg_attribute a
where r.rolname in ('anon','authenticated','service_role')
  and a.attrelid = 'public.audit_logs'::regclass and a.attnum > 0 and not a.attisdropped
order by 1,2;
select policyname, permissive, cmd, roles from pg_policies where schemaname = 'public' and tablename = 'audit_logs';
```

Espere seis triggers habilitados no modo normal, função `SECURITY DEFINER` com `search_path` vazio e todos os acessos diretos a `EXECUTE` falsos. `anon` não lê. `authenticated` só lê quando a RLS reconhece um administrador ativo. Só o serviço tem INSERT direto, limitado às colunas necessárias e aos eventos administrativos enumerados. Nenhum desses papéis deve poder alterar, apagar ou truncar a trilha.

Uma falha do trigger reverte a escrita financeira. Uma perda de conexão **após** o COMMIT pode deixar o cliente sem saber o resultado. Nessa situação, consulte o lançamento e a trilha antes de repetir a operação. A 1.0.7 remove as requisições adicionais de escrita de log. Na 1.0.6, as antigas requisições retornam erro de autorização que o cliente descarta, enquanto o trigger mantém o registro.

Onde uma FK permite `ON DELETE SET NULL`, a alteração secundária passa pelos triggers e é auditada na mesma transação. Os guardas de referências e a sincronização de chaves espelhadas podem recusar a exclusão. Nesses casos, a transação preserva tanto os dados quanto a trilha.

## Testes locais

Com um PostgreSQL vazio e descartável em loopback, execute `psql -X -v ON_ERROR_STOP=1 -f supabase/tests/financial-audit.sql`. No mesmo banco, execute `node supabase/tests/financial-audit-concurrency.mjs` com `SISGERP_TEST_PG_PORT` apontando para a porta descartável. As fixtures simulam claims. Valide Auth e PostgREST reais em um projeto Supabase descartável antes da primeira liberação.

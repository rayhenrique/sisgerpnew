-- Somente em PostgreSQL descartável. Usa papéis e claims simulados, sem Supabase remoto.
\set ON_ERROR_STOP on
\set include_legacy false
\ir restrict_sensitive_access.sql

update public.profiles set role = 'admin'
where id = '00000000-0000-0000-0000-000000000002';
insert into public.audit_logs (action, model_type, model_id, new_values)
values ('revenue.create', 'revenues', 42, '{"amount":20.10}');
grant insert on public.audit_logs to authenticated;
grant select, insert, update, delete on public.revenues, public.expenses to service_role;
grant usage on sequence public.revenues_id_seq, public.expenses_id_seq to service_role;

\ir ../migrations/20261205130000_financial_audit.sql

begin;
do $$
begin
  if (select count(*) from public.audit_logs where source = 'legacy'
      and action = 'revenue.create' and model_id = 42 and new_values = '{"amount":20.10}') <> 1 then
    raise exception 'Histórico preexistente alterado';
  end if;
  if not exists (select from pg_proc where oid = 'sisgerp_private.log_financial_change()'::regprocedure
    and prosecdef and proowner = current_user::regrole and 'search_path=""' = any(proconfig)) then
    raise exception 'Owner ou search_path inesperado';
  end if;
  if has_function_privilege('authenticated', 'sisgerp_private.log_financial_change()', 'EXECUTE') then
    raise exception 'Função do trigger acessível diretamente';
  end if;
end
$$;

set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
insert into public.revenues (id, description, amount, date) values
  (1001, 'Receita A', 9999999999999.99, current_date),
  (1002, 'Receita B', 0.01, current_date);
update public.revenues set amount = amount - 0.01 where id in (1001,1002);
delete from public.revenues where id in (1001,1002);
insert into public.expenses (id, description, amount, date) values
  (1001, 'Despesa A', 0.01, current_date), (1002, 'Despesa B', 0.29, current_date);
update public.expenses set amount = amount + 0.01 where id in (1001,1002);
delete from public.expenses where id in (1001,1002);

do $$
begin
  if exists (select from public.audit_logs) then raise exception 'Operador lê auditoria'; end if;
  begin
    insert into public.audit_logs (user_id, action, model_type, model_id)
    values (auth.uid(), 'revenue.create', 'revenues', 1001);
    raise exception 'Operador pode inserir auditoria';
  exception when insufficient_privilege then null;
  end;
end
$$;
reset role;
reset session authorization;

set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$
begin
  if (select count(*) from public.audit_logs where source = 'trigger') <> 12 then
    raise exception 'Contagem de eventos de lote incorreta';
  end if;
  if exists (select from public.audit_logs where source = 'trigger'
    and (actor_id is distinct from '00000000-0000-0000-0000-000000000001'::uuid
      or actor_db_role is distinct from 'authenticated')) then raise exception 'Autor do JWT incorreto'; end if;
  if not exists (select from public.audit_logs where action = 'revenue.update' and model_id = 1001
    and (old_values->>'amount')::numeric = 9999999999999.99
    and (new_values->>'amount')::numeric = 9999999999999.98) then
    raise exception 'Precisão monetária incorreta';
  end if;
  if (select count(*) from public.audit_logs where source = 'trigger' and (
      (action like '%.create' and old_values is null and new_values is not null)
      or (action like '%.delete' and old_values is not null and new_values is null)
      or (action like '%.update' and old_values is not null and new_values is not null)
    )) <> 12 then raise exception 'Snapshots antes/depois incorretos'; end if;
  begin
    delete from public.audit_logs;
    raise exception 'Administrador autenticado pode apagar histórico';
  exception when insufficient_privilege then null;
  end;
end
$$;
reset role;
reset session authorization;

set local session authorization authenticator;
set local role service_role;
-- Claims simulados de usuário ainda presentes na sessão não atribuem autoria ao serviço.
insert into public.expenses (id, description, amount, date) values (1101, 'Operação privilegiada', .05, current_date);
insert into public.audit_logs (action, model_type, model_id)
values ('user.role.change', 'profiles', 0);
do $$
begin
  if not exists (select from public.audit_logs where model_type = 'expenses' and model_id = 1101
    and source = 'trigger' and actor_id is null and actor_db_role = 'service_role'
    and actor_session_role = 'authenticator') then raise exception 'Papel privilegiado incorreto'; end if;
  if not exists (select from public.audit_logs where action = 'user.role.change' and source = 'application')
    then raise exception 'Log administrativo indisponível'; end if;
  if has_column_privilege('public.audit_logs', 'source', 'INSERT')
    or has_column_privilege('public.audit_logs', 'actor_id', 'INSERT') then
    raise exception 'Serviço controla a origem certificada';
  end if;
  begin
    insert into public.audit_logs (action, model_type, model_id) values ('revenue.create', 'revenues', 999);
    raise exception 'Serviço pode forjar evento financeiro';
  exception when check_violation then null;
  end;
  begin
    update public.audit_logs set new_values = '{}' where model_id = 42;
    raise exception 'Serviço pode alterar histórico';
  exception when insufficient_privilege then null;
  end;
end
$$;
reset role;
reset session authorization;

-- Atribuição direta pelo SQL nunca certifica o claim como JWT validado.
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
insert into public.revenues (id, description, amount, date)
values (1401, 'Operação SQL com troca de papel', .05, current_date);
reset role;
do $$
begin
  if not exists (select from public.audit_logs where model_type = 'revenues' and model_id = 1401
    and actor_id is null and actor_db_role = 'authenticated' and actor_session_role = session_user)
    then raise exception 'Sessão SQL certificou um claim não validado'; end if;
end
$$;

-- A sincronização legada dos campos espelhados pode vetar a cascata financeira.
insert into public.categories (id, name, type) values (1402, 'Referência de teste', 'fonte');
insert into public.categories (id, name, type, parent_id) values (1404, 'Filha de teste', 'bloco', 1402);
insert into public.revenues (id, description, amount, date, fonte_id)
values (1403, 'Receita com referência', .01, current_date, 1402);
do $$
begin
  begin
    delete from public.categories where id = 1402;
    raise exception 'Cascata incompatível deveria falhar';
  exception when foreign_key_violation then null;
  end;
  if exists (select from public.audit_logs where action = 'category.delete' and model_id = 1402)
    or (select amount from public.revenues where id = 1403) is distinct from .01::numeric
    or (select parent_id from public.categories where id = 1404) is distinct from 1402::bigint then
    raise exception 'Cascata recusada deixou efeitos parciais';
  end if;
end
$$;
update public.revenues set source_id = null, fonte_id = null where id = 1403;
delete from public.categories where id = 1402;
do $$
begin
  if not exists (select from public.audit_logs where model_type = 'categories' and model_id = 1404
    and action = 'category.update' and old_values->>'parent_id' = '1402'
    and new_values->'parent_id' = 'null'::jsonb) then raise exception 'SET NULL não auditado'; end if;
end
$$;

alter table public.audit_logs add constraint audit_test_failure
  check (coalesce(new_values->>'description', '') <> 'audit-reject'
    and not (action = 'revenue.delete' and model_id = 1203));
set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$
begin
  begin
    insert into public.revenues (id, description, amount, date)
    values (1201, 'audit-accept', .01, current_date), (1202, 'audit-reject', .02, current_date);
    raise exception 'Falha forçada no log não propagada';
  exception when check_violation then null;
  end;
  if exists (select from public.revenues where id in (1201, 1202)) then
    raise exception 'Escrita financeira parcial';
  end if;
  insert into public.revenues (id, description, amount, date)
  values (1203, 'audit-safe', .03, current_date);
  begin
    update public.revenues set description = 'audit-reject' where id = 1203;
    raise exception 'UPDATE persistiu sem log';
  exception when check_violation then null;
  end;
  begin
    delete from public.revenues where id = 1203;
    raise exception 'DELETE persistiu sem log';
  exception when check_violation then null;
  end;
  if (select description from public.revenues where id = 1203) is distinct from 'audit-safe' then
    raise exception 'Falha do log alterou o registro existente';
  end if;
end
$$;
reset role;
reset session authorization;
do $$
begin
  if exists (select from public.audit_logs where model_type = 'revenues' and model_id in (1201,1202))
    then raise exception 'Registros de auditoria parciais'; end if;
end
$$;
delete from auth.users where id = '00000000-0000-0000-0000-000000000001';
do $$
begin
  if (select count(*) from public.audit_logs where source = 'trigger'
      and user_id is null and actor_id = '00000000-0000-0000-0000-000000000001') <> 13 then
    raise exception 'Exclusão do cadastro apagou autoria histórica';
  end if;
end
$$;
rollback;

do $$
begin
  if exists (select from public.audit_logs where source <> 'legacy') or exists (select from public.expenses where id = 1101) then
    raise exception 'Rollback da transação não preservou a atomicidade';
  end if;
end
$$;

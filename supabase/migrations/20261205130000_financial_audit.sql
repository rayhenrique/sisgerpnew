begin;

alter table public.audit_logs enable row level security;

alter table public.audit_logs
  add column source text not null default 'legacy',
  add column actor_id uuid,
  add column actor_db_role name,
  add column actor_session_role name,
  add constraint audit_logs_source_check check (source in ('legacy', 'application', 'trigger')),
  add constraint audit_logs_application_scope_check check (
    source <> 'application' or
      (model_type = 'profiles' and action in ('user.create', 'user.role.change', 'user.enable', 'user.disable', 'user.update'))
      or (model_type = 'backups' and action in ('backup.create', 'backup.delete', 'backup.restore', 'backup.download'))
      or (model_type = 'backup_schedules' and action in ('backup_schedule.create', 'backup_schedule.update', 'backup_schedule.delete'))
  );
alter table public.audit_logs alter column source set default 'application';

drop policy if exists audit_logs_insert_auth on public.audit_logs;
create policy audit_logs_admin_required on public.audit_logs as restrictive
  for select to authenticated using (exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.active and p.role in ('admin', 'superadmin')
  ));

revoke all on public.audit_logs from public, anon, authenticated, service_role;
revoke all on sequence public.audit_logs_id_seq from public, anon, authenticated, service_role;
do $$
declare
  columns_sql text;
  client_role text;
begin
  if not exists (
    select from pg_roles r cross join pg_class t
    where r.rolname = current_user and t.oid = 'public.audit_logs'::regclass
      and (r.rolsuper or r.rolbypassrls or (t.relowner = r.oid and not t.relforcerowsecurity))
  ) or not has_table_privilege(current_user, 'public.audit_logs', 'INSERT')
    or not has_sequence_privilege(current_user, 'public.audit_logs_id_seq', 'USAGE') then
    raise exception 'Executor da migration sem privilégios para o trigger de auditoria';
  end if;

  select string_agg(quote_ident(attname), ', ' order by attnum) into columns_sql
  from pg_attribute
  where attrelid = 'public.audit_logs'::regclass and attnum > 0 and not attisdropped;
  execute format('revoke all (%s) on public.audit_logs from public, anon, authenticated, service_role', columns_sql);
  foreach client_role in array array['anon', 'authenticated', 'service_role'] loop
    if has_table_privilege(client_role, 'public.audit_logs', 'DELETE,TRUNCATE,TRIGGER')
       or has_any_column_privilege(client_role, 'public.audit_logs', 'INSERT,UPDATE')
       or has_sequence_privilege(client_role, 'public.audit_logs_id_seq', 'UPDATE')
       or has_schema_privilege(client_role, 'sisgerp_private', 'CREATE') then
      raise exception 'Grant efetivo de escrita na auditoria para %', client_role;
    end if;
  end loop;
  if has_any_column_privilege('anon', 'public.audit_logs', 'SELECT') then
    raise exception 'Grant efetivo de leitura da auditoria para anon';
  end if;
end
$$;

grant select on public.audit_logs to authenticated, service_role;
grant insert (user_id, action, model_type, model_id, old_values, new_values)
  on public.audit_logs to service_role;
grant usage on sequence public.audit_logs_id_seq to service_role;

create function sisgerp_private.log_financial_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  execution_role name := coalesce(nullif(current_setting('role', true), 'none'), session_user);
  actor uuid;
  event text;
  row_id bigint;
  before_row jsonb;
  after_row jsonb;
begin
  if tg_op = 'TRUNCATE' then
    raise exception 'TRUNCATE não gera auditoria por registro';
  end if;

  -- A Data API valida o JWT. Operações com credencial de serviço ou SQL
  -- administrativo registram o papel do banco sem atribuir um usuário.
  if session_user = 'authenticator' and execution_role = 'authenticated' then
    actor := auth.uid();
    if actor is null then
      raise exception 'Sessão autenticada sem autor para auditoria';
    end if;
  elsif execution_role = 'anon' then
    raise exception 'Operação sem autor para auditoria';
  end if;

  if tg_op = 'INSERT' then
    event := 'create';
    row_id := new.id;
    after_row := to_jsonb(new);
  elsif tg_op = 'DELETE' then
    event := 'delete';
    row_id := old.id;
    before_row := to_jsonb(old);
  else
    event := 'update';
    row_id := new.id;
    before_row := to_jsonb(old);
    after_row := to_jsonb(new);
    if tg_table_name in ('categories', 'expense_classifications')
       and before_row->'active' is distinct from after_row->'active' then
      event := case when (after_row->>'active')::boolean then 'enable' else 'disable' end;
    end if;
  end if;

  insert into public.audit_logs (
    user_id, actor_id, actor_db_role, actor_session_role, source,
    action, model_type, model_id, old_values, new_values
  ) values (
    actor, actor, execution_role, session_user, 'trigger',
    tg_argv[0] || '.' || event, tg_table_name, row_id, before_row, after_row
  );
  return null;
end
$$;
revoke all on function sisgerp_private.log_financial_change()
  from public, anon, authenticated, service_role;

do $$
begin
  if not exists (
    select from pg_roles where rolname = 'authenticator' and rolcanlogin and not (rolsuper or rolbypassrls)
  ) or not pg_has_role('authenticator', 'authenticated', 'MEMBER') then
    raise exception 'Papel do PostgREST incompatível com a autoria de auditoria';
  end if;
  if exists (
    select from pg_roles
    where rolname in ('anon', 'authenticated', 'service_role', 'authenticator')
      and has_function_privilege(oid, 'sisgerp_private.log_financial_change()', 'EXECUTE')
  ) then
    raise exception 'Grant efetivo de EXECUTE na função de auditoria';
  end if;
end
$$;

create trigger audit_revenues after insert or update or delete on public.revenues
  for each row execute function sisgerp_private.log_financial_change('revenue');
create trigger audit_expenses after insert or update or delete on public.expenses
  for each row execute function sisgerp_private.log_financial_change('expense');
-- Preserva os eventos de cadastros auxiliares após fechar a escrita direta.
create trigger audit_categories after insert or update or delete on public.categories
  for each row execute function sisgerp_private.log_financial_change('category');
create trigger audit_classifications after insert or update or delete on public.expense_classifications
  for each row execute function sisgerp_private.log_financial_change('expense_classification');

create trigger audit_no_truncate_revenues before truncate on public.revenues
  for each statement execute function sisgerp_private.log_financial_change();
create trigger audit_no_truncate_expenses before truncate on public.expenses
  for each statement execute function sisgerp_private.log_financial_change();

commit;

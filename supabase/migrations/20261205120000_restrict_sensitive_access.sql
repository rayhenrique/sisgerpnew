begin;

-- Falha antes do DDL se o projeto não atender aos pré-requisitos.
do $$
declare
  required_table text;
  target_oid oid;
  target_owner oid;
  rls_enabled boolean;
  rls_forced boolean;
  migration_role oid := current_user::regrole;
  migration_bypasses_rls boolean;
  optional_table oid := to_regclass('public.legacy_users');
begin
  select rolsuper or rolbypassrls into migration_bypasses_rls
  from pg_roles where oid = migration_role;

  foreach required_table in array array[
    'public.profiles', 'public.categories', 'public.expense_classifications',
    'public.revenues', 'public.expenses', 'public.city_settings', 'public.audit_logs',
    'public.user_release_views', 'public.report_jobs', 'public.report_schedules',
    'public.report_cache', 'public.backups', 'public.backup_schedules', 'public.restore_jobs',
    'storage.objects', 'storage.buckets'
  ] || case when optional_table is null then array[]::text[]
            else array['public.legacy_users'] end loop
    target_oid := to_regclass(required_table);
    select relowner, relrowsecurity, relforcerowsecurity
      into target_owner, rls_enabled, rls_forced
    from pg_class where oid = target_oid and relkind in ('r', 'p');
    if not found then
      raise exception 'SIS-004.3: tabela obrigatória ausente ou incompatível (%)', required_table;
    end if;
    if pg_has_role('anon', target_owner, 'MEMBER')
      or pg_has_role('authenticated', target_owner, 'MEMBER') then
      raise exception 'SIS-004.3: papel da Data API herda o proprietário de %', required_table;
    end if;
    if not rls_enabled then
      raise exception 'SIS-004.3: habilite e revise a RLS de % antes desta migration', required_table;
    end if;
    if required_table = 'public.profiles'
      and not (migration_bypasses_rls or (target_owner = migration_role and not rls_forced)) then
      raise exception 'SIS-004.3: proprietário da função não pode ler profiles sem recursão de RLS';
    end if;
  end loop;

  if exists (
    select from pg_roles where rolname in ('anon', 'authenticated') and (rolsuper or rolbypassrls)
  ) or pg_has_role('anon', migration_role, 'MEMBER')
    or pg_has_role('authenticated', migration_role, 'MEMBER')
    or pg_has_role('anon', 'service_role', 'MEMBER')
    or pg_has_role('authenticated', 'service_role', 'MEMBER') then
    raise exception 'SIS-004.3: papel da Data API herda autoridade privilegiada';
  end if;

  if exists (select from pg_namespace where nspname = 'sisgerp_private' and nspowner <> migration_role) then
    raise exception 'SIS-004.3: proprietário inesperado do schema sisgerp_private';
  end if;
end
$$;

create schema if not exists sisgerp_private;
revoke all on schema sisgerp_private from public, anon, authenticated;
grant usage on schema sisgerp_private to anon, authenticated;

-- Evita repetir a leitura de profiles em cada linha e evita recursão na RLS.
create function sisgerp_private.has_active_profile()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and active is true
  );
$$;
revoke all on function sisgerp_private.has_active_profile() from public, anon, authenticated, service_role;
grant execute on function sisgerp_private.has_active_profile() to anon, authenticated;

revoke all on public.profiles from public, anon, authenticated;
revoke all (id, name, role, active, updated_at) on public.profiles from public, anon, authenticated;
grant select (id, name, role, active, updated_at), update (name)
  on public.profiles to authenticated;

do $$
declare
  relation text;
  columns text;
  client_role text;
  is_allowed boolean;
begin
  foreach relation in array array[
    'profiles', 'categories', 'expense_classifications', 'revenues', 'expenses',
    'city_settings', 'audit_logs', 'user_release_views'
  ] || case when to_regclass('public.legacy_users') is null then array[]::text[]
            else array['legacy_users'] end loop
    execute format('revoke truncate on public.%I from public, anon, authenticated', relation);
    foreach client_role in array array['anon', 'authenticated'] loop
      if has_table_privilege(client_role, format('public.%I', relation), 'TRUNCATE') then
        raise exception 'SIS-004.3: grant efetivo de TRUNCATE em % para %', relation, client_role;
      end if;
    end loop;
    execute format(
      'create policy sisgerp_active_profile on public.%I as restrictive for all
       to anon, authenticated
       using ((select sisgerp_private.has_active_profile()))
       with check ((select sisgerp_private.has_active_profile()))',
      relation
    );
  end loop;

  -- As APIs existentes de relatórios e de backup usam o cliente de serviço.
  foreach relation in array array[
    'report_jobs', 'report_schedules', 'report_cache',
    'backups', 'backup_schedules', 'restore_jobs'
  ] loop
    select string_agg(quote_ident(attname), ', ' order by attnum)
      into columns from pg_attribute
      where attrelid = format('public.%I', relation)::regclass
        and attnum > 0 and not attisdropped;
    execute format('revoke all on public.%I from public, anon, authenticated', relation);
    execute format(
      'revoke all (%s) on public.%I from public, anon, authenticated', columns, relation
    );
    foreach client_role in array array['anon', 'authenticated'] loop
      if has_table_privilege(client_role, format('public.%I', relation), 'DELETE,TRUNCATE,REFERENCES,TRIGGER')
        or has_any_column_privilege(client_role, format('public.%I', relation), 'SELECT,INSERT,UPDATE,REFERENCES') then
        raise exception 'SIS-004.3: grants efetivos remanescentes em % para %', relation, client_role;
      end if;
    end loop;
    execute format(
      'create policy sisgerp_server_only on public.%I as restrictive for all
       to anon, authenticated using (false) with check (false)', relation
    );
  end loop;

  foreach client_role in array array['anon', 'authenticated'] loop
    select not exists (
      select from pg_attribute
      where attrelid = 'public.profiles'::regclass and attnum > 0 and not attisdropped
        and has_column_privilege(client_role, attrelid, attnum, 'UPDATE')
          is distinct from (client_role = 'authenticated' and attname = 'name')
    ) into is_allowed;
    if not is_allowed
      or has_any_column_privilege(client_role, 'public.profiles', 'INSERT')
      or has_table_privilege(client_role, 'public.profiles', 'DELETE')
      or has_schema_privilege(client_role, 'sisgerp_private', 'CREATE') then
      raise exception 'SIS-004.3: privilégios efetivos inesperados para %', client_role;
    end if;
  end loop;
end
$$;

-- Combina com políticas permissivas existentes e preserva os demais buckets.
create policy sisgerp_private_module_objects on storage.objects
as restrictive for all to anon, authenticated
using (bucket_id not in ('backups', 'report-files'))
with check (bucket_id not in ('backups', 'report-files'));

create policy sisgerp_private_module_buckets on storage.buckets
as restrictive for all to anon, authenticated
using (id not in ('backups', 'report-files'))
with check (id not in ('backups', 'report-files'));

update storage.buckets set public = false
where id in ('backups', 'report-files') and public is true;

commit;

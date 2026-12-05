-- Execute somente em um PostgreSQL descartável, sem o esquema Supabase instalado.
\set ON_ERROR_STOP on
create role anon;
create role authenticated;
create role service_role bypassrls;
create role authenticator login noinherit;
grant authenticated, service_role to authenticator;
create schema auth;
create schema storage;
create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth, storage to anon, authenticated, service_role;
create table storage.buckets (id text primary key, public boolean);
create table storage.objects (bucket_id text not null, name text not null);
alter table storage.objects enable row level security;
alter table storage.buckets enable row level security;
create policy open_test_objects on storage.objects for all to authenticated using (true) with check (true);
create policy open_test_buckets on storage.buckets for all to authenticated using (true) with check (true);
grant all on all tables in schema storage to authenticated, service_role;

\ir ../migrations/0001_init_sisgerp.sql
\ir ../migrations/0003_auth_audit_profiles.sql
\ir ../migrations/0004_profiles_add_superadmin.sql
\ir ../migrations/0005_rbac_audit_policies.sql
\ir ../migrations/0010_reports_module.sql
\ir ../migrations/0011_reports_module_params.sql
\ir ../migrations/0012_reports_permissions.sql
\ir ../migrations/0013_backup_module.sql
\if :{?include_legacy}
\else
\set include_legacy true
\endif
\if :include_legacy
\ir ../migrations/0014_legacy_mysql_dump_support.sql
\endif
\ir ../migrations/20261204184241_create_user_release_views.sql

grant all on public.profiles, public.categories, public.expenses, public.revenues,
  public.audit_logs, public.backups, public.backup_schedules, public.restore_jobs to authenticated;
grant update (storage_path) on public.report_jobs to authenticated;
grant all on public.profiles, public.report_jobs, public.report_cache, public.backups to service_role;
grant usage, select on all sequences in schema public to authenticated;
insert into storage.buckets values ('backups', true), ('report-files', true), ('other', false);
insert into storage.objects values ('backups', 'b'), ('report-files', 'r'), ('other', 'o');

-- Reproduz a contenção já aplicada ao perfil.
grant update (role, active) on public.profiles to anon, authenticated;
revoke update on public.profiles from public, anon, authenticated;
revoke update (id, name, role, active, updated_at) on public.profiles from public, anon, authenticated;
grant update (name) on public.profiles to authenticated;

insert into public.categories (name, type) values ('Categoria de teste', 'fonte');
insert into auth.users values
 ('00000000-0000-0000-0000-000000000001', '{}'),
 ('00000000-0000-0000-0000-000000000002', '{}'),
 ('00000000-0000-0000-0000-000000000003', '{}'),
 ('00000000-0000-0000-0000-000000000004', '{}');
update public.profiles set active = false where id = '00000000-0000-0000-0000-000000000003';
delete from public.profiles where id = '00000000-0000-0000-0000-000000000004';

\if :{?prepare_only}
\quit
\endif
\ir ../migrations/20261205120000_restrict_sensitive_access.sql

select (to_regclass('public.legacy_users') is not null) = :'include_legacy'::boolean as legacy_preserved \gset
\if :legacy_preserved
\else
do $$ begin raise exception 'Tabela opcional não foi preservada'; end $$;
\endif

do $$
begin
  if not exists (
    select from pg_proc p
    where p.oid = 'sisgerp_private.has_active_profile()'::regprocedure
      and p.prosecdef and p.proowner = current_user::regrole
      and 'search_path=""' = any(p.proconfig)
      and not exists (
        select from aclexplode(p.proacl) acl
        where acl.grantee = 0 and acl.privilege_type = 'EXECUTE'
      )
  ) then
    raise exception 'Proprietário, ACL ou search_path inesperados';
  end if;
end
$$;

begin;

set local role service_role;
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-000000000002';
insert into public.report_jobs (user_id, report_key, category, period_start, period_end, format, status)
values ('00000000-0000-0000-0000-000000000001', 'transactions', 'Financeiro', current_date, current_date, 'PDF', 'QUEUED');
reset role;

set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$
begin
  if (select count(*) from public.profiles) <> 1 then raise exception 'profiles isolation'; end if;
  update public.profiles set name = 'Operator';
  if not found then raise exception 'name update denied'; end if;
  insert into public.revenues (description, amount, date) values ('Fixture', 1, current_date);
  update public.revenues set amount = 2 where description = 'Fixture';
  if not found then raise exception 'active user cannot update revenue'; end if;
  delete from public.revenues where description = 'Fixture';
  if not found then raise exception 'active user cannot delete revenue'; end if;
  if has_column_privilege('public.profiles', 'role', 'UPDATE')
    or has_column_privilege('public.profiles', 'active', 'UPDATE') then
    raise exception 'profile security columns writable';
  end if;
  if has_column_privilege('public.report_jobs', 'storage_path', 'UPDATE')
    or has_table_privilege('public.report_jobs', 'INSERT')
    or has_table_privilege('public.report_cache', 'UPDATE')
    or has_table_privilege('public.backups', 'SELECT') then
    raise exception 'privileged table is exposed';
  end if;
  if (select array_agg(bucket_id) from storage.objects) is distinct from array['other'] then
    raise exception 'storage isolation';
  end if;
end
$$;

-- O administrador usa os mesmos grants do operador na Data API.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$
begin
  if (select role from public.profiles) <> 'admin'
    or has_column_privilege('public.profiles', 'role', 'UPDATE') then
    raise exception 'admin profile or grants invalid';
  end if;
end
$$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$
begin
  if exists (select name from public.profiles) then raise exception 'inactive profile visible'; end if;
  update public.profiles set name = 'Invalid';
  if found then raise exception 'inactive profile writable'; end if;
  update public.categories set name = 'Invalid';
  if found then raise exception 'inactive user reached categories'; end if;
end
$$;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
do $$
begin
  if exists (select name from public.profiles) or exists (select id from public.categories) then
    raise exception 'missing profile is authorized';
  end if;
end
$$;
reset role;
do $$
begin
  if (select count(*) from storage.objects) <> 3 then raise exception 'storage objects changed'; end if;
  if exists (select from storage.buckets where public) then raise exception 'public bucket'; end if;
end
$$;
rollback;

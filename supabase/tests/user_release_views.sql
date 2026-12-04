-- Execute somente em um PostgreSQL descartável, sem o esquema Supabase instalado.
\set ON_ERROR_STOP on
begin;

create role anon;
create role authenticated;
create role service_role bypassrls;
create schema auth;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to authenticated;

\ir ../migrations/20261204184241_create_user_release_views.sql

insert into auth.users values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002'),
  ('00000000-0000-0000-0000-000000000003');

set local role service_role;
insert into public.user_release_views (user_id, version) values
  ('00000000-0000-0000-0000-000000000001', '1.1.0'),
  ('00000000-0000-0000-0000-000000000001', '1.2.0'),
  ('00000000-0000-0000-0000-000000000002', '1.1.0')
on conflict (user_id, version) do nothing;
insert into public.user_release_views (user_id, version)
values ('00000000-0000-0000-0000-000000000001', '1.1.0')
on conflict (user_id, version) do nothing;
reset role;

set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$
begin
  if (select array_agg(version order by version) from public.user_release_views)
    is distinct from array['1.1.0', '1.2.0'] then
    raise exception 'Confirmações duplicadas, ausentes ou de outro usuário';
  end if;
  if exists (select from public.user_release_views where confirmed_at is null) then
    raise exception 'Confirmação sem data';
  end if;
  begin
    insert into public.user_release_views (user_id, version)
    values ('00000000-0000-0000-0000-000000000001', '1.3.0');
    raise exception 'Confirmação contornou o catálogo do servidor';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$
begin
  if (select array_agg(version) from public.user_release_views)
    is distinct from array['1.1.0'] then
    raise exception 'Sessão de outro usuário vê confirmações indevidas';
  end if;
end $$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$
begin
  if exists (select from public.user_release_views) then
    raise exception 'Novo usuário vê confirmações de outros usuários';
  end if;
end $$;

set local role anon;
do $$
begin
  perform * from public.user_release_views;
  raise exception 'Usuário anônimo pode ler confirmações';
exception when insufficient_privilege then null;
end $$;

rollback;

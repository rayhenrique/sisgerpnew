-- Rode depois do baseline gerado no mesmo PostgreSQL descartável.
do $$
begin
  if (select count(*) from pg_tables where schemaname = 'public') <> 17
    or exists (select from pg_tables where schemaname = 'public' and not rowsecurity)
    or exists (select from auth.users)
    or exists (select from public.profiles)
    or exists (select from public.expenses)
    or exists (select from public.revenues)
    or exists (select from public.city_settings)
    or exists (select from public.action_plans)
    or (select enabled from sisgerp_private.action_plans_config) is distinct from false
    or (select count(*) from storage.buckets where id in ('backups','report-files') and public is false) <> 2
    or has_column_privilege('authenticated', 'public.profiles', 'role', 'UPDATE')
    or has_column_privilege('authenticated', 'public.profiles', 'active', 'UPDATE')
    or not has_column_privilege('authenticated', 'public.profiles', 'name', 'UPDATE')
    or has_table_privilege('authenticated', 'public.report_jobs', 'UPDATE')
  then
    raise exception 'Baseline, dados ou grants inesperados';
  end if;
end
$$;

begin;
insert into auth.users values ('00000000-0000-0000-0000-000000000015', '{"name":"Pessoa de teste"}');
set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000015';
do $$
begin
  if (select role from public.profiles) is distinct from 'operator' then
    raise exception 'Cadastro Auth ou leitura de perfil indisponível';
  end if;
  insert into public.revenues (description, amount, date) values ('Fixture', 1.00, current_date);
  update public.revenues set amount = 2.00 where description = 'Fixture';
  if not found then raise exception 'UPDATE financeiro indisponível'; end if;
  delete from public.revenues where description = 'Fixture';
  if not found then raise exception 'DELETE financeiro indisponível'; end if;
end
$$;
rollback;

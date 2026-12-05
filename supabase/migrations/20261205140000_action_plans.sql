begin;

-- A ativação da aplicação e a ativação do acesso direto ao banco são independentes.
create table sisgerp_private.action_plans_config (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false
);
revoke all on sisgerp_private.action_plans_config from public, anon, authenticated;
insert into sisgerp_private.action_plans_config default values;

create function sisgerp_private.action_plans_access()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select enabled from sisgerp_private.action_plans_config where singleton),false)
    and sisgerp_private.has_active_profile();
$$;
revoke all on function sisgerp_private.action_plans_access() from public, anon, authenticated;
grant execute on function sisgerp_private.action_plans_access() to authenticated;

create function sisgerp_private.action_plans_admin()
returns boolean language sql stable set search_path = '' as $$
  select exists (
    select from public.profiles where id = (select auth.uid()) and active
      and role in ('admin', 'superadmin')
  );
$$;
revoke all on function sisgerp_private.action_plans_admin() from public, anon, authenticated;
grant execute on function sisgerp_private.action_plans_admin() to authenticated;

create table public.action_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null check (length(btrim(code)) between 1 and 40),
  name text not null check (length(btrim(name)) between 2 and 160),
  description text not null default '' check (length(description) <= 4000),
  objective text not null default '' check (length(objective) <= 4000),
  department text not null check (length(btrim(department)) between 2 and 160),
  start_date date not null,
  end_date date not null check (end_date >= start_date),
  goal numeric(15,2) check (goal >= 0),
  notes text not null default '' check (length(notes) <= 4000),
  status text not null default 'planejado'
    check (status in ('planejado','em_andamento','concluido','suspenso','cancelado')),
  search_text text generated always as (code || ' ' || name || ' ' || department) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid,
  updated_by uuid
);
create unique index action_plans_code_unique on public.action_plans (lower(btrim(code)));

create table public.action_plan_links (
  id bigint generated always as identity primary key,
  plan_id uuid not null references public.action_plans on delete cascade,
  revenue_id bigint unique references public.revenues on delete cascade,
  expense_id bigint unique references public.expenses on delete cascade,
  check (num_nonnulls(revenue_id, expense_id) = 1)
);
create index action_plan_links_plan on public.action_plan_links (plan_id, id);

create table public.action_plan_history (
  id bigint generated always as identity primary key,
  plan_id uuid not null,
  resource text not null check (resource in ('plan','link')),
  operation text not null check (operation in ('INSERT','UPDATE','DELETE')),
  actor_id uuid,
  db_role name not null,
  recorded_at timestamptz not null default now(),
  old_values jsonb,
  new_values jsonb
);
create index action_plan_history_plan on public.action_plan_history (plan_id, id desc);

alter table public.action_plans enable row level security;
alter table public.action_plan_links enable row level security;
alter table public.action_plan_history enable row level security;
revoke all on public.action_plans, public.action_plan_links, public.action_plan_history from public, anon, authenticated, service_role;
revoke all on sequence public.action_plan_links_id_seq, public.action_plan_history_id_seq from public, anon, authenticated;
grant select on public.action_plans, public.action_plan_links, public.action_plan_history to authenticated;
grant insert (code,name,description,objective,department,start_date,end_date,goal,notes,status),
      update (code,name,description,objective,department,start_date,end_date,goal,notes,status),
      delete on public.action_plans to authenticated;
grant insert (plan_id,revenue_id,expense_id), update (plan_id), delete on public.action_plan_links to authenticated;

create policy action_plans_read on public.action_plans for select to authenticated
  using ((select sisgerp_private.action_plans_access()));
create policy action_plans_manage on public.action_plans for all to authenticated
  using ((select sisgerp_private.action_plans_access()) and (select sisgerp_private.action_plans_admin()))
  with check ((select sisgerp_private.action_plans_access()) and (select sisgerp_private.action_plans_admin()));
create policy action_plan_links_manage on public.action_plan_links for all to authenticated
  using ((select sisgerp_private.action_plans_access())) with check ((select sisgerp_private.action_plans_access()));
create policy action_plan_history_read on public.action_plan_history for select to authenticated
  using ((select sisgerp_private.action_plans_access()));

create function sisgerp_private.action_plan_stamp()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  new.updated_by := case when session_user = 'authenticator' and current_user = 'authenticated' then auth.uid() end;
  if tg_op = 'INSERT' then new.created_by := new.updated_by; end if;
  return new;
end;
$$;
revoke all on function sisgerp_private.action_plan_stamp() from public, anon, authenticated;

create function sisgerp_private.action_plan_audit()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  before_row jsonb;
  after_row jsonb;
  before_plan uuid;
  after_plan uuid;
  caller name := coalesce(nullif(current_setting('role',true),'none'), session_user);
  author uuid := case when session_user = 'authenticator' and caller = 'authenticated' then auth.uid() end;
begin
  if tg_op <> 'INSERT' then before_row := to_jsonb(old) - 'search_text'; end if;
  if tg_op <> 'DELETE' then after_row := to_jsonb(new) - 'search_text'; end if;
  before_plan := (before_row->>tg_argv[1])::uuid;
  after_plan := (after_row->>tg_argv[1])::uuid;
  if before_plan is not null and after_plan is not null and before_plan <> after_plan then
    insert into public.action_plan_history (plan_id,resource,operation,actor_id,db_role,old_values)
    values (before_plan,tg_argv[0],'DELETE',author,caller,before_row);
    before_row := null;
  end if;
  insert into public.action_plan_history (plan_id,resource,operation,actor_id,db_role,old_values,new_values)
  values (coalesce(after_plan,before_plan),tg_argv[0],case when tg_op = 'UPDATE' and before_row is null then 'INSERT' else tg_op end,
    author,caller,before_row,after_row);
  return null;
end;
$$;
revoke all on function sisgerp_private.action_plan_audit() from public, anon, authenticated, service_role;
create trigger action_plan_stamp before insert or update on public.action_plans
  for each row execute function sisgerp_private.action_plan_stamp();
create trigger action_plan_audit after insert or update or delete on public.action_plans
  for each row execute function sisgerp_private.action_plan_audit('plan','id');
create trigger action_plan_link_audit after insert or update or delete on public.action_plan_links
  for each row execute function sisgerp_private.action_plan_audit('link','plan_id');

create function public.action_plan_save_entry(kind text, entry bigint, plan uuid, payload jsonb)
returns bigint language plpgsql set search_path = '' as $$
declare saved bigint;
begin
  if not sisgerp_private.action_plans_access() then
    raise insufficient_privilege using message = 'Plano de Ação indisponível.';
  end if;
  if length(btrim(coalesce(payload->>'description',''))) < 2
    or coalesce((payload->>'amount')::numeric,0) <= 0 or (payload->>'date') is null
    or num_nonnulls(payload->>'fonte_id',payload->>'bloco_id',payload->>'grupo_id',payload->>'acao_id') <> 4
    or (kind = 'expenses' and payload->>'classification_id' is null) then
    raise check_violation using message = 'Confira os campos obrigatórios do lançamento.';
  end if;

  if kind = 'revenues' then
    if entry is null then
      insert into public.revenues (description, amount, date, source_id, category_id, fonte_id, bloco_id, grupo_id, acao_id)
      select v.description, v.amount, v.date, v.source_id, v.category_id, v.fonte_id, v.bloco_id, v.grupo_id, v.acao_id
      from jsonb_populate_record(null::public.revenues, payload) v returning id into saved;
    else
      update public.revenues r set (description, amount, date, source_id, category_id, fonte_id, bloco_id, grupo_id, acao_id) =
        (select v.description, v.amount, v.date, v.source_id, v.category_id, v.fonte_id, v.bloco_id, v.grupo_id, v.acao_id from jsonb_populate_record(null::public.revenues, payload) v)
      where r.id = entry returning r.id into saved;
    end if;
  elsif kind = 'expenses' then
    if entry is null then
      insert into public.expenses (description, amount, date, source_id, category_id, classification_id, fonte_id, bloco_id, grupo_id, acao_id, expense_classification_id)
      select v.description, v.amount, v.date, v.source_id, v.category_id, v.classification_id, v.fonte_id, v.bloco_id, v.grupo_id, v.acao_id, v.expense_classification_id
      from jsonb_populate_record(null::public.expenses, payload) v returning id into saved;
    else
      update public.expenses r set (description, amount, date, source_id, category_id, classification_id, fonte_id, bloco_id, grupo_id, acao_id, expense_classification_id) =
        (select v.description, v.amount, v.date, v.source_id, v.category_id, v.classification_id, v.fonte_id, v.bloco_id, v.grupo_id, v.acao_id, v.expense_classification_id from jsonb_populate_record(null::public.expenses, payload) v)
      where r.id = entry returning r.id into saved;
    end if;
  else
    raise invalid_parameter_value using message = 'Tipo de lançamento inválido.';
  end if;
  if saved is null then raise no_data_found using message = 'Lançamento não encontrado.'; end if;
  if kind = 'revenues' then
    if plan is null then delete from public.action_plan_links where revenue_id = saved;
    else
      insert into public.action_plan_links(plan_id,revenue_id) values(plan,saved)
      on conflict(revenue_id) do update set plan_id = excluded.plan_id
      where action_plan_links.plan_id <> excluded.plan_id;
    end if;
  else
    if plan is null then delete from public.action_plan_links where expense_id = saved;
    else
      insert into public.action_plan_links(plan_id,expense_id) values(plan,saved)
      on conflict(expense_id) do update set plan_id = excluded.plan_id
      where action_plan_links.plan_id <> excluded.plan_id;
    end if;
  end if;
  return saved;
end;
$$;
revoke all on function public.action_plan_save_entry(text,bigint,uuid,jsonb) from public, anon, authenticated;
grant execute on function public.action_plan_save_entry(text,bigint,uuid,jsonb) to authenticated;

create view public.action_plan_entries with (security_invoker = true) as
select l.id,l.plan_id,r.id::text as entry_id,'revenues'::text as kind,r.description,r.date,r.amount,
       r.category_id,null::bigint as classification_id
from public.action_plan_links l join public.revenues r on r.id = l.revenue_id
union all
select l.id,l.plan_id,d.id::text,'expenses',d.description,d.date,d.amount,d.category_id,d.classification_id
from public.action_plan_links l join public.expenses d on d.id = l.expense_id;
revoke all on public.action_plan_entries from public, anon, authenticated;
grant select on public.action_plan_entries to authenticated;

create view public.action_plan_candidates with (security_invoker = true) as
select r.id::text as id,r.id as sort_id,'revenues'::text as kind,r.description,r.date,r.amount::text as amount,l.plan_id as attached_plan
from public.revenues r left join public.action_plan_links l on l.revenue_id=r.id
where (select sisgerp_private.action_plans_access())
union all
select d.id::text,d.id,'expenses',d.description,d.date,d.amount::text,l.plan_id
from public.expenses d left join public.action_plan_links l on l.expense_id=d.id
where (select sisgerp_private.action_plans_access());
revoke all on public.action_plan_candidates from public, anon, authenticated;
grant select on public.action_plan_candidates to authenticated;

create view public.action_plan_overview with (security_invoker = true) as
select p.*, totals.income::text as income, totals.spent::text as spent,
  (totals.income-totals.spent)::text as balance,
  case when p.goal is not null then greatest(p.goal-totals.income,0)::text end as remaining,
  round(totals.income*100/nullif(p.goal,0),2)::text as funding_percent,
  round(totals.spent*100/nullif(totals.income,0),2)::text as consumption_percent
from public.action_plans p
cross join lateral (
  select coalesce(sum(amount) filter (where kind='revenues'),0) as income,
         coalesce(sum(amount) filter (where kind='expenses'),0) as spent
  from public.action_plan_entries where plan_id=p.id
) totals;
revoke all on public.action_plan_overview from public, anon, authenticated;
grant select on public.action_plan_overview to authenticated;

create function public.action_plan_details(plan uuid)
returns jsonb language sql stable set search_path = '' as $$
  select to_jsonb(p) || jsonb_build_object(
    'monthly', coalesce((
      select jsonb_agg(to_jsonb(m) order by month) from (
        select to_char(date_trunc('month', e.date::timestamp),'YYYY-MM') as month,
          coalesce(sum(e.amount) filter (where e.kind='revenues'),0)::text as income,
          coalesce(sum(e.amount) filter (where e.kind='expenses'),0)::text as spent
        from public.action_plan_entries e where e.plan_id=p.id group by 1
      ) m
    ),'[]'::jsonb),
    'categories', coalesce((
      select jsonb_agg(to_jsonb(g) order by name, id) from (
        select c.id, coalesce(c.name,'Sem categoria') as name, sum(e.amount)::text as amount
        from public.action_plan_entries e left join public.categories c on c.id=e.category_id
        where e.plan_id=p.id and e.kind='expenses' group by c.id,c.name
      ) g
    ),'[]'::jsonb),
    'classifications', coalesce((
      select jsonb_agg(to_jsonb(g) order by name, id) from (
        select c.id, coalesce(c.name,'Sem classificação') as name, sum(e.amount)::text as amount
        from public.action_plan_entries e left join public.expense_classifications c on c.id=e.classification_id
        where e.plan_id=p.id and e.kind='expenses' group by c.id,c.name
      ) g
    ),'[]'::jsonb)
  ) from public.action_plan_overview p where p.id=plan;
$$;
revoke all on function public.action_plan_details(uuid) from public, anon, authenticated;
grant execute on function public.action_plan_details(uuid) to authenticated;

commit;

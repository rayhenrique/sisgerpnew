begin;

create function public.source_balance_options(allow_plans boolean)
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'categories', (select coalesce(jsonb_agg(jsonb_build_object('id', id::text, 'name', concat_ws(' — ', nullif(code, ''), name), 'type', type)
                        order by type, name, id), '[]') from public.categories),
    'classifications', (select coalesce(jsonb_agg(jsonb_build_object('id', id::text, 'name', concat_ws(' — ', nullif(code, ''), name))
                             order by name, id), '[]') from public.expense_classifications),
    'plans', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', code || ' — ' || name)
                    order by code, id), '[]') from public.action_plans
              where allow_plans and (select sisgerp_private.action_plans_access()))
  ) where (select sisgerp_private.has_active_profile());
$$;

create function public.source_balance_report(
  start_on date, end_on date, source_filter text, category_filter bigint, classification_filter bigint,
  plan_filter uuid, negative_only boolean, include_previous boolean, allow_plans boolean,
  selected_source text, page_number integer
)
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with access as (
    select allow_plans and (select sisgerp_private.action_plans_access()) as plans
    where (select sisgerp_private.has_active_profile()) and start_on <= end_on
  ), entries as (
    select 'receita'::text as kind, id, date, description, amount, fonte_id, source_id,
           bloco_id, grupo_id, acao_id, category_id, null::bigint as classification_id, null::bigint as expense_classification_id
    from public.revenues
    where date <= end_on and (include_previous or date >= start_on)
    union all
    select 'despesa', id, date, description, amount, fonte_id, source_id,
           bloco_id, grupo_id, acao_id, category_id, classification_id, expense_classification_id
    from public.expenses
    where date <= end_on and (include_previous or date >= start_on)
  ), filtered as materialized (
    select e.kind, e.id, e.date, e.description, e.amount, f.id as source_id,
           c.id as category_id, c.name as category, cl.id as classification_id, cl.name as classification,
           coalesce(lr.plan_id, le.plan_id) as plan_id
    from entries e cross join access a
    left join public.categories f on f.type = 'fonte' and f.id = coalesce(e.fonte_id, e.source_id)
      and (e.fonte_id is null or e.source_id is null or e.fonte_id = e.source_id)
    left join public.categories c on c.type = 'acao' and c.id = coalesce(e.acao_id, e.category_id)
      and (e.acao_id is null or e.category_id is null or e.acao_id = e.category_id)
    left join public.expense_classifications cl on cl.id = coalesce(e.classification_id, e.expense_classification_id)
      and (e.classification_id is null or e.expense_classification_id is null or e.classification_id = e.expense_classification_id)
    left join public.action_plan_links lr on a.plans and e.kind = 'receita' and lr.revenue_id = e.id
    left join public.action_plan_links le on a.plans and e.kind = 'despesa' and le.expense_id = e.id
    left join public.categories selector on selector.id = category_filter
    where (source_filter = 'all' or source_filter = coalesce(f.id::text, 'unassigned'))
      and (category_filter is null or case selector.type
        when 'bloco' then e.bloco_id = selector.id
        when 'grupo' then e.grupo_id = selector.id
        when 'acao' then c.id = selector.id
      end)
      and (classification_filter is null or e.kind = 'receita' or cl.id = classification_filter)
      and (plan_filter is null or (a.plans and coalesce(lr.plan_id, le.plan_id) = plan_filter))
  ), aggregates as (
    select source_id,
      coalesce(sum(case when kind = 'receita' then amount else -amount end) filter (where date < start_on), 0) as opening,
      coalesce(sum(amount) filter (where date >= start_on and kind = 'receita'), 0) as income,
      coalesce(sum(amount) filter (where date >= start_on and kind = 'despesa'), 0) as expense,
      count(*) as count
    from filtered group by source_id
  ), sources as (
    select id, concat_ws(' — ', nullif(code, ''), name) as name
    from public.categories where type = 'fonte' and (source_filter = 'all' or source_filter = id::text)
    union all
    select null, 'Sem fonte' where exists (select 1 from aggregates where source_id is null)
  ), summary as (
    select coalesce(s.id::text, 'unassigned') as key, s.name,
           coalesce(a.opening, 0) as opening, coalesce(a.income, 0) as income, coalesce(a.expense, 0) as expense,
           coalesce(a.count, 0) as count
    from sources s left join aggregates a on a.source_id is not distinct from s.id
  ), visible as (
    select *, opening + income - expense as final
    from summary where not negative_only or opening + income - expense < 0
  ), totals as (
    select coalesce(sum(opening), 0) as opening, coalesce(sum(income), 0) as income, coalesce(sum(expense), 0) as expense,
           coalesce(sum(count), 0) as count from visible
  ), detail as materialized (
    select * from filtered
    where coalesce(source_id::text, 'unassigned') = selected_source and exists (select 1 from visible where key = selected_source)
  ), period as (
    select * from detail where date >= start_on
  ), monthly as (
    select to_char(date, 'YYYY-MM') as month,
           coalesce(sum(amount) filter (where kind = 'receita'), 0)::text as income,
           coalesce(sum(amount) filter (where kind = 'despesa'), 0)::text as expense
    from period group by 1
  ), distributions as (
    select 'categories' as kind, coalesce(category, 'Sem categoria') as name,
           sum(amount)::text as amount, category_id as id
    from period where kind = 'despesa' group by category_id, category
    union all
    select 'classifications', coalesce(classification, 'Sem classificação'), sum(amount)::text, classification_id
    from period where kind = 'despesa' group by classification_id, classification
  ), transactions as (
    select id::text as id, kind, date, amount::text as amount, description, date < start_on as previous
    from detail order by date desc, kind, detail.id desc
    limit 25 offset greatest(coalesce(page_number, 1)::bigint - 1, 0) * 25
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'key', key, 'name', name, 'opening', opening::text, 'income', income::text, 'expense', expense::text,
      'result', (income - expense)::text, 'final', final::text,
      'consumption', case when opening + income > 0 then round(expense / (opening + income) * 100, 2)::text end,
      'count', count) order by (key = 'unassigned'), name, key) from visible), '[]'),
    'totals', jsonb_build_object(
      'opening', t.opening::text, 'income', t.income::text, 'expense', t.expense::text,
      'result', (t.income - t.expense)::text, 'final', (t.opening + t.income - t.expense)::text,
      'consumption', case when t.opening + t.income > 0 then round(t.expense / (t.opening + t.income) * 100, 2)::text end,
      'count', t.count),
    'unassigned', coalesce((select count from aggregates where source_id is null), 0),
    'detail', case when exists (select 1 from visible where key = selected_source) then jsonb_build_object(
      'count', (select count(*) from detail),
      'transactions', coalesce((select jsonb_agg(to_jsonb(x) order by date desc, kind, id::bigint desc) from transactions x), '[]'),
      'monthly', coalesce((select jsonb_agg(to_jsonb(m) order by month) from monthly m), '[]'),
      'categories', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'amount', amount) order by name, id)
                              from distributions where kind = 'categories'), '[]'),
      'classifications', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'amount', amount) order by name, id)
                                   from distributions where kind = 'classifications'), '[]'),
      'plans', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.code || ' — ' || p.name)
                                         order by p.code, p.id) from public.action_plans p
                         where p.id in (select plan_id from detail)), '[]')
    ) end
  ) from totals t cross join access;
$$;

revoke all on function public.source_balance_options(boolean) from public, anon, service_role;
grant execute on function public.source_balance_options(boolean) to authenticated;
revoke all on function public.source_balance_report(date,date,text,bigint,bigint,uuid,boolean,boolean,boolean,text,integer)
  from public, anon, service_role;
grant execute on function public.source_balance_report(date,date,text,bigint,bigint,uuid,boolean,boolean,boolean,text,integer)
  to authenticated;

commit;

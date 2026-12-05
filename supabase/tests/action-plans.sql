-- Após aplicar o bootstrap em PostgreSQL descartável, com os stubs de Auth e Storage.
\set ON_ERROR_STOP on
begin;
insert into auth.users values
  ('00000000-0000-0000-0000-000000000001','{"name":"Admin"}'),
  ('00000000-0000-0000-0000-000000000002','{"name":"Operador"}'),
  ('00000000-0000-0000-0000-000000000003','{"name":"Inativo"}');
update public.profiles set role='admin' where id='00000000-0000-0000-0000-000000000001';
update public.profiles set active=false where id='00000000-0000-0000-0000-000000000003';

set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub='00000000-0000-0000-0000-000000000001';
do $$
begin
  if sisgerp_private.action_plans_access() then raise exception 'Recurso ligado por padrão'; end if;
  begin
    insert into public.action_plans(code,name,department,start_date,end_date)
    values ('X','Bloqueado','Setor',current_date,current_date);
    raise exception 'Escrita com configuração desligada';
  exception when insufficient_privilege then null;
  end;
end
$$;
reset role;
reset session authorization;
update sisgerp_private.action_plans_config set enabled=true;
insert into public.categories(id,name,code,type) values(5200,'Fonte fixture','20','fonte');
insert into public.expense_classifications(id,name,code) values(5300,'Classe fixture','20');

set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub='00000000-0000-0000-0000-000000000001';
insert into public.action_plans(code,name,department,start_date,end_date,goal)
values ('A','Plano A','Setor','2026-01-01','2026-12-31',20), ('B','Plano B','Setor','2026-01-01','2026-12-31',null);
update public.action_plans set notes='Revisado' where code='A';

set local request.jwt.claim.sub='00000000-0000-0000-0000-000000000002';
do $$
declare
  a uuid := (select id from public.action_plans where code='A');
  b uuid := (select id from public.action_plans where code='B');
  entry bigint;
  spending bigint;
  payload jsonb := '{"description":"Receita conjunta","amount":0.01,"date":"2026-01-01",
    "source_id":"5200","category_id":"5200","fonte_id":"5200","bloco_id":"5200","grupo_id":"5200","acao_id":"5200"}';
begin
  if (select count(*) from public.action_plans) <> 2 then raise exception 'Operador não vê planos'; end if;
  update public.action_plans set name='Não autorizado' where code='A';
  if found then raise exception 'Operador pode editar planos'; end if;
  begin
    perform public.action_plan_save_entry('revenues',null,'00000000-0000-0000-0000-000000000099',payload);
    raise exception 'Vínculo inválido deveria falhar';
  exception when foreign_key_violation then null;
  end;
  if exists (select from public.revenues where description='Receita conjunta') then
    raise exception 'Receita gravada sem o vínculo';
  end if;
  spending := public.action_plan_save_entry('expenses',null,a,
    payload || '{"description":"Despesa conjunta","classification_id":"5300","expense_classification_id":"5300"}'::jsonb);
  if (public.action_plan_details(a)#>>'{classifications,0,name}') <> 'Classe fixture' then
    raise exception 'Classificação da despesa conjunta não refletida';
  end if;
  delete from public.action_plan_links where expense_id=spending;
  if not exists (select from public.expenses where id=spending)
    or exists (select from public.action_plan_links where expense_id=spending) then
    raise exception 'Desvinculação excluiu a despesa ou deixou vínculo';
  end if;
  entry := public.action_plan_save_entry('revenues',null,a,payload);
  begin
    insert into public.action_plan_links(plan_id,revenue_id) values (b,entry);
    raise exception 'Lançamento em dois planos';
  exception when unique_violation then null;
  end;
  insert into public.action_plan_links(plan_id,expense_id)
    select a,id from public.expenses where description='Despesa lote';
  update public.revenues set amount=0.29 where id=entry;
  if (select income from public.action_plan_overview where id=a)::numeric <> 0.29 then
    raise exception 'Edição financeira não refletida';
  end if;
  perform public.action_plan_save_entry('revenues',entry,b,payload);
  if not exists (select from public.action_plan_links where plan_id=b and revenue_id=entry)
    or not exists (select from public.action_plan_history where plan_id=a and operation='DELETE' and resource='link') then
    raise exception 'Troca de plano ou histórico incompleto';
  end if;
  delete from public.revenues where id=entry;
  if exists (select from public.action_plan_links where revenue_id=entry) then raise exception 'Vínculo órfão'; end if;
end
$$;

insert into public.expenses(description,amount,date)
select 'Despesa lote',0.01,'2026-03-01'::date from generate_series(1,1101);
insert into public.action_plan_links(plan_id,expense_id)
select p.id,d.id from public.action_plans p cross join public.expenses d where p.code='A' and d.description='Despesa lote';
do $$
declare p uuid := (select id from public.action_plans where code='A');
begin
  if (select count(*) from public.action_plan_entries where plan_id=p) <> 1101
    or (public.action_plan_details(p)->>'spent')::numeric <> 11.01
    or (public.action_plan_details(p)->>'balance')::numeric <> -11.01
    or (public.action_plan_details(p)#>>'{classifications,0,amount}')::numeric <> 11.01 then
    raise exception 'Agregação, precisão ou paginação de referência incorreta';
  end if;
  begin
    insert into public.action_plan_history(plan_id,resource,operation,db_role)
    values (p,'plan','UPDATE','postgres');
    raise exception 'Operador pode forjar histórico';
  exception when insufficient_privilege then null;
  end;
end
$$;

set local request.jwt.claim.sub='00000000-0000-0000-0000-000000000003';
do $$
begin
  if exists (select from public.action_plans) or exists (select from public.action_plan_history) then
    raise exception 'Perfil inativo autorizado';
  end if;
end
$$;

set local request.jwt.claim.sub='00000000-0000-0000-0000-000000000001';
delete from public.action_plans where code='A';
do $$
begin
  if (select count(*) from public.expenses where description='Despesa lote') <> 1101
    or exists (select from public.action_plan_links)
    or not exists (select from public.action_plan_history where resource='plan' and operation='DELETE'
      and actor_id='00000000-0000-0000-0000-000000000001') then
    raise exception 'Exclusão não preservou registros ou histórico';
  end if;
end
$$;
rollback;

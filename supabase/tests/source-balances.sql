-- Execute após o bootstrap em PostgreSQL descartável, com os stubs de Auth e Storage.
\set ON_ERROR_STOP on
begin;

insert into auth.users values
  ('00000000-0000-0000-0000-000000000018','{"name":"Operador"}'),
  ('00000000-0000-0000-0000-000000000019','{"name":"Inativo"}');
update public.profiles set active = false where id = '00000000-0000-0000-0000-000000000019';
insert into public.categories(id,name,code,type,parent_id) values
  (1801,'Fonte A','0181','fonte',null), (1802,'Fonte B','0182','fonte',null),
  (1803,'Fonte C','0183','fonte',null), (1804,'Fonte D','0184','fonte',null),
  (1811,'Bloco A','01811','bloco',1801), (1812,'Grupo A','01812','grupo',1811),
  (1813,'Ação A','01813','acao',1812);
insert into public.expense_classifications(id,name,code) values (1821,'Classe A','01821');
insert into public.revenues(id,description,amount,date,fonte_id,source_id,bloco_id,grupo_id,acao_id) values
  (1830,'Anterior',100,'2026-01-31',1801,1801,1811,1812,1813),
  (1831,'No fim',4,'2026-03-01',null,1801,1811,1812,1813),
  (1832,'Depois',99,'2026-03-02',1801,1801,1811,1812,1813),
  (1833,'Somente anterior',12,'2026-01-01',1803,1803,null,null,null),
  (1834,'Somente receita',7,'2026-02-05',1804,1804,null,null,null),
  (1835,'Sem cadastro',2,'2026-02-02',null,null,null,null,null),
  (1836,'Fonte divergente',3,'2026-02-02',1801,1802,null,null,null),
  (1837,'Categoria usada como fonte',5,'2026-02-02',1813,1813,null,null,null);
insert into public.revenues(id,description,amount,date,fonte_id,bloco_id,grupo_id,acao_id)
  select 20000 + n, 'Lote', 0.01, '2026-02-01'::date, 1801,1811,1812,1813 from generate_series(1,1101) n;
insert into public.expenses(id,description,amount,date,source_id,bloco_id,grupo_id,acao_id,classification_id) values
  (1841,'Despesa anterior',10,'2026-01-01',1801,1811,1812,1813,1821),
  (1842,'No início',20.02,'2026-02-01',1801,1811,1812,1813,1821),
  (1843,'Somente despesa',30,'2026-02-03',1802,null,null,null,null),
  (1844,'Sem fonte',1,'2026-02-02',null,null,null,null,null);

update sisgerp_private.action_plans_config set enabled = true;
insert into public.action_plans(id,code,name,department,start_date,end_date)
  values ('00000000-0000-0000-0000-000000000020','018','Plano teste','Setor','2026-01-01','2026-12-31');
insert into public.action_plan_links(plan_id,revenue_id) values ('00000000-0000-0000-0000-000000000020',1830);
insert into public.action_plan_links(plan_id,expense_id) values ('00000000-0000-0000-0000-000000000020',1842);

set local session authorization authenticator;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000018';
do $$
declare
  report jsonb;
  plan uuid := '00000000-0000-0000-0000-000000000020';
  opts jsonb := public.source_balance_options(true);
begin
  if not exists (select 1 from jsonb_array_elements(opts->'categories') x where x->>'id' = '1801' and x->>'type' = 'fonte')
    or opts#>>'{plans,0,id}' is distinct from plan::text
    or public.source_balance_options(false)->'plans' is distinct from '[]'::jsonb then
    raise exception 'Opções de filtros';
  end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','all',null,null,null,false,true,false,'1801',1);
  if (report#>>'{totals,opening}')::numeric is distinct from 102 or
     (report#>>'{totals,income}')::numeric is distinct from 32.01 or
     (report#>>'{totals,expense}')::numeric is distinct from 51.02 or
     (report#>>'{totals,result}')::numeric is distinct from -19.01 or
     (report#>>'{totals,final}')::numeric is distinct from 82.99 or
     (report#>>'{unassigned}')::int is distinct from 4 or
     (report#>>'{detail,count}')::int is distinct from 1105 or
     (report#>>'{detail,monthly,0,income}')::numeric is distinct from 11.01 or
     (report#>>'{detail,monthly,1,income}')::numeric is distinct from 4 or
     (report#>>'{detail,categories,0,amount}')::numeric is distinct from 20.02 or
     (report#>>'{detail,classifications,0,amount}')::numeric is distinct from 20.02 or
     report#>>'{detail,transactions,0,id}' is distinct from '1831' or
     report#>'{detail,plans}' is distinct from '[]'::jsonb then
    raise exception 'Reconciliação, precisão, detalhes e limites de data';
  end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','1801',1811,1821,null,false,true,true,'1801',45);
  if (report#>>'{totals,final}')::numeric is distinct from 84.99 or
     (report#>>'{totals,consumption}')::numeric is distinct from 19.06 or
     jsonb_array_length(report#>'{detail,transactions}') <> 5 or
     report#>>'{detail,transactions,4,id}' is distinct from '1841' or
     report#>>'{detail,transactions,4,previous}' is distinct from 'true' or
     report#>>'{detail,plans,0,id}' is distinct from plan::text then
    raise exception 'Paginação, bloco, classificação, percentual e plano relacionado';
  end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','all',1812,1821,plan,false,true,true,'1801',1);
  if (report#>>'{totals,final}')::numeric is distinct from 79.98 or (report#>>'{totals,count}')::int is distinct from 2 then
    raise exception 'Filtro por grupo e plano deve alcançar o saldo anterior';
  end if;
  report := public.source_balance_report('2026-02-01','2026-03-01','all',1813,1821,plan,false,true,false,'1801',1);
  if (report#>>'{totals,count}')::int is distinct from 0 then raise exception 'Filtro de plano acessível com flag desligada'; end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','all',null,null,null,true,false,false,'1801',1);
  if jsonb_array_length(report->'rows') <> 2 or
     (report#>>'{totals,opening}')::numeric is distinct from 0 or
     (report#>>'{totals,final}')::numeric is distinct from -35.01 or
     (report#>>'{detail,count}')::int is distinct from 1103 then
    raise exception 'Saldo do período e filtro negativo';
  end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','1803',null,null,null,false,true,false,'1803',1);
  if (report#>>'{totals,final}')::numeric is distinct from 12 or report#>'{detail,monthly}' is distinct from '[]'::jsonb then
    raise exception 'Fonte sem movimento no período';
  end if;

  report := public.source_balance_report('2026-02-01','2026-03-01','unassigned',null,null,null,false,true,false,'unassigned',1);
  if (report#>>'{totals,final}')::numeric is distinct from 9 or (report#>>'{detail,count}')::int is distinct from 4 then
    raise exception 'Lançamentos sem fonte confiável';
  end if;
end
$$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000019';
do $$
begin
  if public.source_balance_options(true) is not null
     or public.source_balance_report('2026-02-01','2026-03-01','all',null,null,null,false,true,true,null,1) is not null then
    raise exception 'Conta inativa pode consultar';
  end if;
end
$$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000099';
do $$
begin
  if public.source_balance_report('2026-02-01','2026-03-01','all',null,null,null,false,true,true,null,1) is not null then
    raise exception 'Conta sem perfil pode consultar';
  end if;
  if has_function_privilege('anon','public.source_balance_options(boolean)','EXECUTE') or
     has_function_privilege('anon','public.source_balance_report(date,date,text,bigint,bigint,uuid,boolean,boolean,boolean,text,integer)','EXECUTE') then
    raise exception 'Anônimo recebeu EXECUTE';
  end if;
end
$$;
rollback;

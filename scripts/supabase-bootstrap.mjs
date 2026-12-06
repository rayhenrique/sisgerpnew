import { readFileSync } from "node:fs";

const migrations = [
  "0001_init_sisgerp",
  "0003_auth_audit_profiles",
  "0004_profiles_add_superadmin",
  "0005_rbac_audit_policies",
  "0007_expense_classifications_constraints",
  "0008_expense_classifications_active_guard_fix",
  "0009_categories_constraints",
  "0010_reports_module",
  "0011_reports_module_params",
  "0012_reports_permissions",
  "0013_backup_module",
  "0015_clean_sample_data",
  "0016_create_backups_storage_bucket",
  "20261204184241_create_user_release_views",
  "20261205120000_restrict_sensitive_access",
  "20261205130000_financial_audit",
  "20261205140000_action_plans",
  "20261205150000_source_balances",
];

const prerequisites = `do $$
begin
  if to_regclass('auth.users') is null or to_regclass('storage.buckets') is null
     or to_regclass('storage.objects') is null or to_regprocedure('auth.uid()') is null then
    raise exception 'Auth e Storage gerenciados são obrigatórios';
  end if;
  if exists (
    select from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f')
  ) or to_regnamespace('sisgerp_private') is not null then
    raise exception 'Baseline permitido somente em projeto novo, com schema public sem tabelas ou views';
  end if;
  if exists (select from auth.users)
     or exists (select from storage.buckets where id in ('backups', 'report-files')) then
    raise exception 'Baseline requer Auth sem usuários e buckets SISGERP inexistentes';
  end if;
end
$$;`;

const permissions = `-- A instalação nova não depende de grants padrão do projeto.
grant select, insert, update, delete on public.categories, public.expense_classifications,
  public.revenues, public.expenses, public.city_settings to authenticated;
grant select, insert on public.audit_logs to authenticated;
grant usage, select on sequence public.categories_id_seq, public.expense_classifications_id_seq,
  public.revenues_id_seq, public.expenses_id_seq, public.city_settings_id_seq,
  public.audit_logs_id_seq to authenticated;
grant select, insert, update, delete on public.profiles, public.categories,
  public.expense_classifications, public.revenues, public.expenses, public.city_settings,
  public.audit_logs, public.report_jobs, public.report_schedules, public.report_cache,
  public.backups, public.backup_schedules, public.restore_jobs to service_role;
grant usage, select on sequence public.categories_id_seq, public.expense_classifications_id_seq,
  public.revenues_id_seq, public.expenses_id_seq, public.city_settings_id_seq,
  public.audit_logs_id_seq to service_role;
alter function public.handle_new_user() set search_path = '';
revoke execute on function public.handle_new_user() from public, anon, authenticated;
insert into storage.buckets (id, name, public) values ('report-files', 'report-files', false)
on conflict (id) do update set public = false;`;

const argument = process.argv[2];
if (process.argv.length > 3 || (argument && argument !== "--versions")) {
  throw new Error("Uso: node scripts/supabase-bootstrap.mjs [--versions]");
}

if (argument === "--versions") {
  process.stdout.write(migrations.map((name) => name.split("_")[0]).join("\n") + "\n");
} else {
  const fragments = migrations.map((name) => {
    const url = new URL("../supabase/migrations/" + name + ".sql", import.meta.url);
    let sql = readFileSync(url, "utf8").replaceAll("\r\n", "\n").trim();
    if (["20261205120000_restrict_sensitive_access", "20261205130000_financial_audit", "20261205140000_action_plans", "20261205150000_source_balances"].includes(name)) {
      if (!sql.startsWith("begin;\n") || !sql.endsWith("\ncommit;")) {
        throw new Error("Limites transacionais inesperados em " + name);
      }
      sql = sql.slice("begin;\n".length, -"\ncommit;".length).trim();
      if (name === "20261205120000_restrict_sensitive_access") sql = permissions + "\n\n" + sql;
    }
    return "-- " + name + "\n" + sql;
  });

  process.stdout.write([
    "-- SISGERP 1.2.0 — baseline para projeto Supabase novo",
    "begin;",
    prerequisites,
    ...fragments,
    "commit;",
    "",
  ].join("\n\n"));
}

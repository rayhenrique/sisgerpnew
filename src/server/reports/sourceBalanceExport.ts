import { formatPlanMoney } from "@/features/actionPlans/model";
import {
  balanceColumns, filterLabels, formatPercent, sourceBalanceScope,
  type Balance, type SourceBalanceFilters, type SourceBalanceOptions, type SourceBalanceReport,
} from "@/features/reports/sourceBalances/model";

export function sourceBalanceExportRows(report: SourceBalanceReport, filters: SourceBalanceFilters, options: SourceBalanceOptions, detailKey?: string) {
  const columns = balanceColumns(filters.previous);
  const values = (balance: Balance) => columns.map(({ key }) => key === "consumption" ? formatPercent(balance[key]) : formatPlanMoney(balance[key]));
  const detailRow = report.rows.find((row) => row.key === detailKey);
  const detail = report.detail;
  return [
    ["Saldos por Fonte de Recurso"],
    ...filterLabels(filters, options),
    [sourceBalanceScope],
    ...(report.unassigned ? [[report.unassigned + " lançamento(s) sem fonte identificável no recorte."]] : []),
    ["Fonte", ...columns.map(({ label }) => label)],
    ...report.rows.map((row) => [row.name, ...values(row)]),
    ["Total geral", ...values(report.totals)],
    ...(detail && detailRow ? [
      [],
      ["Detalhamento de " + detailRow.name],
      ["Mês", "Receitas", "Despesas"],
      ...detail.monthly.map((row) => [row.month, formatPlanMoney(row.income), formatPlanMoney(row.expense)]),
      ["Categoria da despesa", "Total no período"],
      ...detail.categories.map((row) => [row.name, formatPlanMoney(row.amount)]),
      ["Classificação da despesa", "Total no período"],
      ...detail.classifications.map((row) => [row.name, formatPlanMoney(row.amount)]),
      ...(detail.plans.length ? [["Planos de Ação relacionados"], ...detail.plans.map((row) => [row.name])] : []),
    ] : []),
  ];
}

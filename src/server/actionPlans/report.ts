import { renderReportRows } from "@/server/reports/renderRows";
import { actionPlanStatuses, formatPlanMoney, type PlanDetails } from "@/features/actionPlans/model";

export function actionPlanReportRows(plan: PlanDetails) {
  const money = formatPlanMoney;
  return [
    ["Plano de Ação", plan.code + " — " + plan.name],
    ["Setor", plan.department],
    ["Período", plan.start_date + " a " + plan.end_date],
    ["Situação", actionPlanStatuses[plan.status]],
    ["Descrição", plan.description],
    ["Objetivo", plan.objective],
    ["Observações", plan.notes],
    ["Meta financeira", money(plan.goal)],
    ["Receitas vinculadas", money(plan.income)],
    ["Despesas vinculadas", money(plan.spent)],
    ["Saldo gerencial", money(plan.balance)],
    ["Falta captar", money(plan.remaining)],
    ["Captação", plan.funding_percent === null ? "—" : plan.funding_percent + "%"],
    ["Consumo", plan.consumption_percent === null ? "—" : plan.consumption_percent + "%"],
    ["Mês", "Receitas", "Despesas"],
    ...plan.monthly.map((month) => [month.month, money(month.income), money(month.spent)]),
    ["Categoria", "Despesas"],
    ...plan.categories.map((item) => [item.name, money(item.amount)]),
    ["Classificação", "Despesas"],
    ...plan.classifications.map((item) => [item.name, money(item.amount)]),
  ];
}

export function renderActionPlanReport(plan: PlanDetails, format: "pdf" | "xlsx") {
  return renderReportRows(actionPlanReportRows(plan), "Plano de Ação", format);
}

import writeExcelFile, { type SheetData } from "write-excel-file/node";

import type { TransactionRow, SummaryByCategoryRow } from "@/server/reports/services/reportData";
import type { BalanceByCategoryLevelRow } from "@/server/reports/models/types";

const LEVEL_LABEL: Record<string, string> = {
  fonte: "Fonte",
  bloco: "Bloco",
  grupo: "Grupo",
  acao: "Ação",
};

async function renderSheet(sheet: string, data: SheetData) {
  const rows = data.length === 1 ? [] : data;
  return new Uint8Array(await writeExcelFile([{ sheet, data: rows }]).toBuffer());
}

export function renderTransactionsXlsx(rows: TransactionRow[]) {
  return renderSheet("Transações", [
    ["Data", "Tipo", "Descrição", "Categoria", "Valor"],
    ...rows.map((row) => [row.date, row.type, row.description, row.categoryName ?? "", row.amount]),
  ]);
}

export function renderSummaryByCategoryXlsx(rows: SummaryByCategoryRow[]) {
  return renderSheet("Resumo", [
    ["Categoria", "Receitas", "Despesas", "Saldo"],
    ...rows.map((row) => [row.categoryName, row.receitas, row.despesas, row.total]),
  ]);
}

export function renderBalanceByCategoryLevelXlsx(rows: BalanceByCategoryLevelRow[]) {
  return renderSheet("Saldo por Nível", [
    ["Nível", "Categoria", "Receitas", "Despesas", "Saldo"],
    ...rows.map((row) => [LEVEL_LABEL[row.level] ?? row.level, row.categoryName, row.receitas, row.despesas, row.saldo]),
  ]);
}

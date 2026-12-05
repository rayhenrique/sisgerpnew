import { describe, expect, it } from "vitest";
import readExcelFile from "read-excel-file/node";

import { renderBalanceByCategoryLevelXlsx, renderSummaryByCategoryXlsx, renderTransactionsXlsx } from "./renderXlsx";

describe("renderXlsx", () => {
  it("preserva os cabeçalhos e tipos das transações, incluindo texto iniciado por igual", async () => {
    const bytes = await renderTransactionsXlsx([{
      date: "2026-01-01",
      type: "receita",
      description: "=Texto de teste",
      amount: 10.25,
      categoryId: "1",
      categoryName: "Saúde & Educação",
    }]);
    expect(await readExcelFile(bytes)).toEqual([{ sheet: "Transações", data: [
      ["Data", "Tipo", "Descrição", "Categoria", "Valor"],
      ["2026-01-01", "receita", "=Texto de teste", "Saúde & Educação", 10.25],
    ] }]);
  });

  it("preserva moeda numérica e valores negativos no resumo", async () => {
    const bytes = await renderSummaryByCategoryXlsx([
      { categoryId: null, categoryName: "Sem categoria", despesas: 10, receitas: 5, total: -5 },
    ]);
    expect(await readExcelFile(bytes)).toEqual([{ sheet: "Resumo", data: [
      ["Categoria", "Receitas", "Despesas", "Saldo"],
      ["Sem categoria", 5, 10, -5],
    ] }]);
  });

  it("preserva a aba de saldo vazia sem lançamentos", async () => {
    const bytes = await renderBalanceByCategoryLevelXlsx([]);
    expect(await readExcelFile(bytes)).toEqual([{ sheet: "Saldo por Nível", data: [] }]);
  });
});

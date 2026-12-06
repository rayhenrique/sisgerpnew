import { PDFDocument } from "pdf-lib";
import readExcelFile from "read-excel-file/node";
import { describe, expect, it } from "vitest";

import { sourceBalanceQuery } from "@/features/reports/sourceBalances/query";
import type { SourceBalanceFilters, SourceBalanceOptions, SourceBalanceReport } from "@/features/reports/sourceBalances/model";
import { renderReportRows } from "./renderRows";
import { sourceBalanceExportRows } from "./sourceBalanceExport";

const filters: SourceBalanceFilters = {
  start: "2026-01-01", end: "2026-01-31", source: "15", category: "16",
  classification: "17", plan: "", negative: true, previous: false,
};
const options: SourceBalanceOptions = {
  categories: [{ id: "15", name: "=Fonte A", type: "fonte" }, { id: "16", name: "Ação A", type: "acao" }],
  classifications: [{ id: "17", name: "Classe A" }],
  plans: [],
};
const balance = { opening: "0", income: "9999999999999999.98", expense: "9999999999999999.99", result: "-0.01", final: "-0.01", consumption: "100.00", count: 2 };
const report: SourceBalanceReport = { rows: [{ key: "15", name: "=Fonte A", ...balance }], totals: balance, unassigned: 1, detail: null };

describe("relatório de saldos por fonte", () => {
  it("valida limites, datas, ordem e filtros", () => {
    const raw = { ...filters, negative: "true", previous: "false" };
    expect(sourceBalanceQuery.parse(raw)).toMatchObject(filters);
    expect(sourceBalanceQuery.safeParse({ ...raw, category: "9223372036854775808" }).success).toBe(false);
    expect(sourceBalanceQuery.safeParse({ ...raw, end: "2026-01-00" }).success).toBe(false);
    expect(sourceBalanceQuery.safeParse({ ...raw, start: "2026-02-01" }).success).toBe(false);
    expect(sourceBalanceQuery.safeParse({ ...raw, source: "Sem fonte" }).success).toBe(false);
  });

  it("exporta filtros e totais exatos com o rótulo do período", async () => {
    const rows = sourceBalanceExportRows(report, filters, options);
    expect(rows).toContainEqual(["Fonte", "=Fonte A"]);
    expect(rows).toContainEqual(["Classificação da despesa", "Classe A"]);
    expect(rows).toContainEqual(["Fonte", "Receitas do período", "Despesas do período", "Saldo do período", "Consumo"]);
    expect(rows.at(-1)).toEqual(["Total geral", "R$ 9.999.999.999.999.999,98", "R$ 9.999.999.999.999.999,99", "-R$ 0,01", "100,00%"]);
    expect((await PDFDocument.load(await renderReportRows(rows, "Saldos", "pdf"))).getPageCount()).toBeGreaterThan(0);
    const sheets = await readExcelFile(await renderReportRows(rows, "Saldos", "xlsx"));
    expect(sheets[0].data).toContainEqual(rows.at(-1));
    expect(sheets[0].data).toContainEqual(["Fonte", "=Fonte A", null, null, null]);
  });

  it("expõe o resultado e o saldo gerencial separadamente quando inclui saldo anterior", () => {
    const rows = sourceBalanceExportRows(report, { ...filters, previous: true }, options);
    expect(rows).toContainEqual(["Fonte", "Saldo anterior", "Receitas do período", "Despesas do período", "Resultado do período", "Saldo final gerencial", "Consumo"]);
  });
});

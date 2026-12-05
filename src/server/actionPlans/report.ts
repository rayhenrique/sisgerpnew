import { PDFDocument, StandardFonts, type PDFFont } from "pdf-lib";
import writeExcelFile, { type SheetData } from "write-excel-file/node";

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

function printable(text: string, font: PDFFont) {
  return Array.from(text, (character) => {
    if (/\s/u.test(character)) return " ";
    try { font.encodeText(character); return character; } catch { return "?"; }
  }).join("");
}

function fitLines(text: string, font: PDFFont, maxWidth: number) {
  const lines: string[] = [];
  let line = "";
  for (const word of text.split(/ +/)) {
    const candidate = line ? line + " " + word : word;
    if (font.widthOfTextAtSize(candidate, 10) <= maxWidth) {
      line = candidate;
      continue;
    }
    if (line) lines.push(line);
    line = "";
    for (const character of word) {
      if (font.widthOfTextAtSize(line + character, 10) > maxWidth) {
        lines.push(line);
        line = "";
      }
      line += character;
    }
  }
  lines.push(line);
  return lines;
}

export async function renderActionPlanReport(plan: PlanDetails, format: "pdf" | "xlsx") {
  const rows = actionPlanReportRows(plan);
  if (format === "xlsx") {
    return new Uint8Array(await writeExcelFile([{ sheet: "Plano de Ação", data: rows as SheetData }]).toBuffer());
  }

  const pdf = await PDFDocument.create();
  const font = await pdf.embedFont(StandardFonts.Helvetica);
  let page = pdf.addPage();
  let y = page.getHeight() - 44;
  for (const row of rows) {
    const lines = fitLines(printable(row.join("  |  "), font), font, page.getWidth() - 80);
    for (const line of lines) {
      if (y < 44) {
        page = pdf.addPage();
        y = page.getHeight() - 44;
      }
      page.drawText(line, { x: 40, y, size: 10, font });
      y -= 15;
    }
    y -= 3;
  }
  return pdf.save();
}

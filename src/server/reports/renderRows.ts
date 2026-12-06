import { PDFDocument, StandardFonts, type PDFFont } from "pdf-lib";
import writeExcelFile, { type SheetData } from "write-excel-file/node";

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

export async function renderReportRows(rows: string[][], sheet: string, format: "pdf" | "xlsx") {
  if (format === "xlsx") {
    return new Uint8Array(await writeExcelFile([{ sheet, data: rows as SheetData }]).toBuffer());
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

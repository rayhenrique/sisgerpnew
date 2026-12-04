import { publishedSchema, versionSchema } from "./schema.mjs";
import { compareSemVer } from "./semver.mjs";

const categories = new Map([
  ["Funcionalidades", "funcionalidades"],
  ["Melhorias", "melhorias"],
  ["Correções", "correções"],
  ["Interno", null],
]);

/** @param {string} markdown */
export function parseChangelog(markdown) {
  const [title, ...lines] = markdown.split(/\r?\n/);
  if (title !== "# Changelog") throw new Error("Use '# Changelog' no início do arquivo.");

  /** @type {{ version: string; sections: Map<string, string[]> }[]} */
  const releases = [];
  /** @type {string[] | undefined} */
  let items;

  for (const [index, line] of lines.entries()) {
    if (!line.trim()) continue;
    const invalid = (message) => new Error(`CHANGELOG.md, linha ${index + 2}: ${message}`);
    const release = releases.at(-1);

    if (line.startsWith("## ")) {
      const version = versionSchema.safeParse(line.slice(3));
      if (!version.success) throw invalid("use '## X.Y.Z' com uma versão SemVer estável.");
      if (release && compareSemVer(release.version, version.data) <= 0) {
        throw invalid("as versões devem ser únicas e estar em ordem decrescente.");
      }
      releases.push({ version: version.data, sections: new Map() });
      items = undefined;
    } else if (line.startsWith("### ")) {
      const label = line.slice(4);
      if (!release || !categories.has(label)) throw invalid("seção ausente ou desconhecida.");
      if (release.sections.has(label)) throw invalid(`seção repetida: ${label}.`);
      items = [];
      release.sections.set(label, items);
    } else {
      const text = line.slice(2);
      if (!items || !line.startsWith("- ") || !text.trim() || text !== text.trim()) {
        throw invalid("use itens de uma linha iniciados por '- ' dentro de uma seção.");
      }
      if (items.includes(text)) throw invalid("item repetido na seção.");
      items.push(text);
    }
  }

  if (!releases.length) throw new Error("O changelog deve conter ao menos uma versão.");

  const catalog = [];
  for (const { version, sections } of releases) {
    if (!sections.size) throw new Error(`A versão ${version} deve conter ao menos uma seção.`);
    const notes = [];
    for (const [label, texts] of sections) {
      if (!texts.length) throw new Error(`A seção ${label} da versão ${version} está vazia.`);
      const category = categories.get(label);
      if (category) notes.push(...texts.map((text) => ({ category, text })));
    }
    if (new Set(notes.map(({ text }) => text)).size !== notes.length) {
      throw new Error(`A versão ${version} tem novidades repetidas em seções diferentes.`);
    }
    if (notes.length) catalog.push({ version, notes });
  }

  return { version: releases[0].version, catalog: publishedSchema.parse(catalog) };
}

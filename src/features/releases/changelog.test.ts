import { describe, expect, it } from "vitest";

import { parseChangelog } from "./changelog.mjs";

const changelog = (...lines: string[]) => ["# Changelog", "", ...lines].join("\n");
const correction = (version: string) => [`## ${version}`, "### Correções", "- Corrigimos a consulta."];

describe("changelog de novidades", () => {
  it("preserva as versões visíveis e omite itens e versões exclusivamente internas", () => {
    const result = parseChangelog(changelog(
      "## 1.10.1", "### Interno", "- Manutenção da infraestrutura.",
      "## 1.10.0", "### Funcionalidades", "- Consulte o histórico de novidades.",
      "### Melhorias", "- O menu ficou mais fácil de ler.",
      "### Interno", "- Ajuste da compilação.",
      ...correction("1.2.0"),
    ).replaceAll("\n", "\r\n"));

    expect(result).toEqual({
      version: "1.10.1",
      catalog: [
        { version: "1.10.0", notes: [
          { category: "funcionalidades", text: "Consulte o histórico de novidades." },
          { category: "melhorias", text: "O menu ficou mais fácil de ler." },
        ] },
        { version: "1.2.0", notes: [{ category: "correções", text: "Corrigimos a consulta." }] },
      ],
    });
  });

  it.each(["1.02.0", "v1.2.0", "1.2.0-rc.1"])("recusa a versão %s", (version) => {
    expect(() => parseChangelog(changelog(...correction(version)))).toThrow(/SemVer/);
  });

  it.each(["1.2.0", "1.10.0"])("recusa a versão duplicada ou fora de ordem %s", (version) => {
    expect(() => parseChangelog(changelog(...correction("1.2.0"), ...correction(version))))
      .toThrow(/ordem decrescente/);
  });

  it("recusa lista vazia, seção desconhecida, conteúdo solto e novidades duplicadas", () => {
    for (const lines of [
      ["## 1.0.0", "### Correções"],
      ["## 1.0.0", "### Outros", "- Texto."],
      ["## 1.0.0", "Texto sem seção."],
      [...correction("1.0.0"), "### Correções", "- Outra correção."],
      [...correction("1.0.0"), "- Corrigimos a consulta."],
      [...correction("1.0.0"), "### Melhorias", "- Corrigimos a consulta."],
    ]) {
      expect(() => parseChangelog(changelog(...lines))).toThrow();
    }
  });

  it("recusa títulos incorretos e notas visíveis de mais de 200 caracteres", () => {
    expect(() => parseChangelog("# Histórico")).toThrow(/# Changelog/);
    expect(() => parseChangelog(changelog("## 1.0.0", "### Melhorias", `- ${"a".repeat(201)}`)))
      .toThrow();
  });
});

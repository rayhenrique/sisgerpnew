import { describe, expect, it } from "vitest";

import { releasesForVersion, type ReleaseNoteGroup } from "./catalog";
import { publishedSchema } from "./schema.mjs";
import { compareSemVer } from "./semver.mjs";

const notes = [{ category: "melhorias", text: "Consulte os lançamentos com mais facilidade." }] as const;
const releases: ReleaseNoteGroup[] = ["1.10.0", "1.2.0", "1.1.0"].map((version) => ({
  version,
  notes: [...notes],
}));

describe("SemVer", () => {
  it("ordena componentes numéricos sem perda de precisão", () => {
    expect(compareSemVer("1.10.0", "1.2.0")).toBe(1);
    expect(compareSemVer("9007199254740993.0.0", "9007199254740992.0.0")).toBe(1);
  });

  it("segue a precedência de pré-releases e ignora metadados de build", () => {
    const sequence = ["alpha", "alpha.1", "alpha.beta", "beta", "beta.2", "beta.11", "rc.1"]
      .map((suffix) => `1.0.0-${suffix}`).concat("1.0.0");
    for (let index = 1; index < sequence.length; index++) {
      expect(compareSemVer(sequence[index - 1], sequence[index])).toBe(-1);
    }
    expect(compareSemVer("1.0.0+build.1", "1.0.0+build.2")).toBe(0);
  });

  it("rejeita formatos incompatíveis com SemVer", () => {
    for (const value of ["v1.0.0", "1.01.0", "1.0.0-alpha.01", "1.0.0\n"]) {
      expect(() => compareSemVer(value, "1.0.0")).toThrow();
    }
  });
});

describe("catálogo implantado", () => {
  it("mantém as releases acumuladas e oculta versões futuras em um rollback", () => {
    expect(releasesForVersion(releases, "1.10.0")).toEqual(releases);
    expect(releasesForVersion(releases, "1.2.0")).toEqual(releases.slice(1));
    expect(releasesForVersion(releases, "1.0.0")).toEqual([]);
  });

  it("rejeita versões duplicadas, grupos vazios e categorias inválidas", () => {
    expect(publishedSchema.safeParse([releases[0], releases[0]]).success).toBe(false);
    expect(publishedSchema.safeParse([{ version: "2.0.0", notes: [] }]).success).toBe(false);
    expect(publishedSchema.safeParse([{ version: "2.0.0", notes: [
      { category: "internas", text: "Detalhes de manutenção" },
    ] }]).success).toBe(false);
  });
});

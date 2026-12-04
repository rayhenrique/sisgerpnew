import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { existsSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";

import { parseChangelog } from "../src/features/releases/changelog.mjs";

const read = (file) => readFileSync(new URL(`../${file}`, import.meta.url), "utf8");
const [mode, ...extra] = process.argv.slice(2);
assert.ok((mode === undefined || mode === "--generate") && !extra.length, "Use --generate ou execute sem argumentos.");

const { version, catalog } = parseChangelog(read("CHANGELOG.md"));
const manifest = JSON.parse(read("package.json"));
const lock = JSON.parse(read("package-lock.json"));
assert.equal(manifest.version, version, "A versão do package.json diverge do primeiro bloco do CHANGELOG.md.");
assert.equal(lock.version, version, "A versão do package-lock.json diverge do CHANGELOG.md.");
assert.equal(lock.packages?.[""]?.version, version, "A versão raiz do lockfile diverge do CHANGELOG.md.");

if (mode === "--generate") {
  const output = new URL("../src/features/releases/generated-catalog.json", import.meta.url);
  const data = `${JSON.stringify(catalog, null, 2)}\n`;
  if (!existsSync(output) || readFileSync(output, "utf8") !== data) {
    const temporary = new URL(`generated-catalog.${randomUUID()}.tmp`, output);
    try {
      writeFileSync(temporary, data, { flag: "wx" });
      renameSync(temporary, output);
    } finally {
      rmSync(temporary, { force: true });
    }
  }
}

console.log(`Changelog válido para ${version}. ${catalog.length} versão(ões) com novidades.`);

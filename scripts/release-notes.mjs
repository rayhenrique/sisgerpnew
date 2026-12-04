import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { isDeepStrictEqual } from "node:util";

import { pendingSchema, publishedSchema, versionSchema } from "../src/features/releases/schema.mjs";
import { compareSemVer } from "../src/features/releases/semver.mjs";

const pendingPath = "releases/pending.json";
const publishedPath = "releases/published.json";
const manifestPath = ".release-please-manifest.json";
const configPath = "release-please-config.json";
const read = (path) => readFileSync(path, "utf8");
const git = (...args) => execFileSync("git", args, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
const [mode, base] = process.argv.slice(2);

function readAtBase(path) {
  return JSON.parse(git("show", `${base}:${path}`));
}

function releaseNotes(previous, pending, version) {
  return pending.length ? [{ version, notes: pending }, ...previous] : previous;
}

function writeIfChanged(path, records) {
  if (!isDeepStrictEqual(JSON.parse(read(path)), records)) {
    writeFileSync(path, `${JSON.stringify(records, null, 2)}\n`);
  }
}

const version = versionSchema.parse(JSON.parse(read("package.json")).version);
const manifest = JSON.parse(read(manifestPath));
const lock = JSON.parse(read("package-lock.json"));
assert.equal(manifest["."], version, "Manifesto e package.json divergem.");
assert.equal(lock.version, version, "Lockfile e package.json divergem.");
assert.equal(lock.packages[""].version, version, "A versão raiz no lockfile diverge.");

const changelogVersions = [...read("CHANGELOG.md").matchAll(/^## +(?:\[([\d.]+)\](?=\(|\s|$)|([\d.]+)(?=\s|$))/gm)]
  .map((match) => match[1] ?? match[2]);
assert.equal(changelogVersions[0], version, "O CHANGELOG.md deve começar pela versão atual.");
assert.equal(new Set(changelogVersions).size, changelogVersions.length, "Versões repetidas no CHANGELOG.md.");

if (mode) {
  assert.ok(["--prepare", "--release", "--regular"].includes(mode), "Modo de validação desconhecido.");
  assert.match(base ?? "", /^[a-f0-9]{40}$/, "Informe o SHA completo da base.");

  const previousVersion = JSON.parse(git("show", `${base}:package.json`)).version;
  const hasBaseManifest = Boolean(git("ls-tree", base, manifestPath).trim());
  if (!hasBaseManifest) {
    assert.equal(mode, "--regular", "O bootstrap deve entrar em um PR comum.");
    assert.equal(previousVersion, "0.1.0");
    assert.equal(version, "1.0.0");
    assert.deepEqual(JSON.parse(read(publishedPath)), []);
    const bootstrap = JSON.parse(read(configPath))["bootstrap-sha"];
    assert.match(bootstrap, /^[a-f0-9]{40}$/);
    git("merge-base", "--is-ancestor", bootstrap, base);
  } else {
    const previous = publishedSchema.parse(readAtBase(publishedPath));
    if (mode === "--regular") {
      assert.equal(version, previousVersion, "Atualize a versão somente pelo Release Please.");
      assert.deepEqual(JSON.parse(read(publishedPath)), previous, "Adicione notas em releases/pending.json.");
      assert.equal(read("CHANGELOG.md"), git("show", `${base}:CHANGELOG.md`),
        "O changelog técnico é gerado pelo Release Please.");
    } else {
      assert.ok(compareSemVer(version, previousVersion) > 0, "A versão da release deve avançar.");
      const pending = pendingSchema.parse(readAtBase(pendingPath));
      if (mode === "--prepare") {
        const branchPending = pendingSchema.parse(JSON.parse(read(pendingPath)));
        const branchPublished = publishedSchema.parse(JSON.parse(read(publishedPath)));
        assert.ok(
          (isDeepStrictEqual(branchPending, pending) && isDeepStrictEqual(branchPublished, previous)) ||
          (!branchPending.length && isDeepStrictEqual(branchPublished, releaseNotes(previous, pending, version))),
          "A branch de release não está sincronizada com a base esperada.",
        );
        writeIfChanged(publishedPath, releaseNotes(previous, pending, version));
        writeIfChanged(pendingPath, []);
        if (previousVersion === "1.0.0") {
          const bootstrap = JSON.parse(read(configPath))["bootstrap-sha"];
          const changelog = read("CHANGELOG.md");
          const linked = changelog.replace("/compare/v1.0.0...", `/compare/${bootstrap}...`);
          if (linked !== changelog) writeFileSync("CHANGELOG.md", linked);
        }
      }
      assert.deepEqual(JSON.parse(read(pendingPath)), [], "A release deve consumir as notas pendentes da base.");
      assert.deepEqual(JSON.parse(read(publishedPath)), releaseNotes(previous, pending, version),
        "As notas publicadas devem corresponder às pendências da base e preservar o histórico.");
    }
  }
}

pendingSchema.parse(JSON.parse(read(pendingPath)));
const published = publishedSchema.parse(JSON.parse(read(publishedPath)));
for (const release of published) {
  assert.ok(compareSemVer(release.version, version) <= 0, `Versão futura nas notas: ${release.version}`);
  assert.ok(changelogVersions.includes(release.version), `Versão ausente no changelog: ${release.version}`);
}

console.log(`Versionamento e notas válidos para ${version}.`);

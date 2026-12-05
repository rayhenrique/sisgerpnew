import { existsSync, readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";

const tracked = execFileSync("git", ["ls-files", "-z"], { encoding: "utf8" })
  .split("\0").filter((name) => name && existsSync(name));

const allowedSql = /^(?:supabase\/(?:migrations|tests)\/[^/]+\.sql|deploy\/VALIDAR_MIGRACAO_MYSQL_127_0_0_1_2\.sql)$/i;
const rejected = tracked.filter((name) =>
  /\.(?:dump|dmp|bak|backup|sql(?:\.(?:gz|zip|xz|zst|7z))?)$/i.test(name) && !allowedSql.test(name)
);
const dumpSignature = /^(?:-- (?:PostgreSQL database dump|MySQL dump|phpMyAdmin SQL Dump)|COPY .+ FROM stdin;)/im;
for (const name of tracked.filter((file) => allowedSql.test(file))) {
  if (dumpSignature.test(readFileSync(name, "utf8"))) rejected.push(name);
}
if (rejected.length) {
  console.error("Exportações de banco versionadas são proibidas. Revise os caminhos:");
  console.error(rejected.join("\n"));
  process.exitCode = 1;
}

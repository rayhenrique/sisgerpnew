import { z } from "zod";
import { compareSemVer, isStableVersion } from "./semver.mjs";

export const versionSchema = z.string().max(64).refine(isStableVersion);
const note = z.strictObject({
  category: z.enum(["funcionalidades", "melhorias", "correções"]),
  text: z.string().min(1).max(200).refine((text) => text === text.trim() && !/[\r\n]/.test(text)),
});

export const publishedSchema = z.array(z.strictObject({
  version: versionSchema,
  notes: z.array(note).min(1),
})).refine(
  (entries) => entries.every((entry, index) => index === 0 ||
    (isStableVersion(entry.version) && isStableVersion(entries[index - 1].version) &&
      compareSemVer(entries[index - 1].version, entry.version) > 0)),
  "As versões publicadas devem ser únicas e estar em ordem decrescente.",
);

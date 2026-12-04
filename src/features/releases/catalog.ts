import { z } from "zod";

import packageInfo from "../../../package.json";
import notes from "../../../releases/published.json";
import { publishedSchema } from "./schema.mjs";
import { compareSemVer, isStableVersion } from "./semver.mjs";

export type ReleaseNoteGroup = z.infer<typeof publishedSchema>[number];

export function releasesForVersion(releases: ReleaseNoteGroup[], deployed: string) {
  if (!isStableVersion(deployed)) return [];
  return releases.filter(({ version }) => compareSemVer(version, deployed) <= 0);
}

const parsed = publishedSchema.safeParse(notes);
export const deployedReleases = parsed.success ? releasesForVersion(parsed.data, packageInfo.version) : [];

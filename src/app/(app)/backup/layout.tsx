import { redirect } from "next/navigation";
import { connection } from "next/server";

import { isBackupModuleEnabled } from "@/lib/featureFlags.server";

export default async function BackupLayout({ children }: { children: React.ReactNode }) {
  await connection();
  if (!isBackupModuleEnabled()) redirect("/dashboard");

  return children;
}

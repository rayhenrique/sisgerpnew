import { connection } from "next/server";

import { isBackupModuleEnabled, isPainelGestorEnabled } from "@/lib/featureFlags.server";
import { AppShell } from "@/components/app/AppShell";
import { AuthGate } from "@/features/auth/AuthGate";

export default async function AppLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  await connection();
  return (
    <AuthGate>
      <AppShell
        painelGestorEnabled={isPainelGestorEnabled()}
        backupModuleEnabled={isBackupModuleEnabled()}
      >
        {children}
      </AppShell>
    </AuthGate>
  );
}


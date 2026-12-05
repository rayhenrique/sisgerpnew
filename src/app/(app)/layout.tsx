import { connection } from "next/server";

import { isActionPlansEnabled, isBackupModuleEnabled, isPainelGestorEnabled } from "@/lib/featureFlags.server";
import { AppShell } from "@/components/app/AppShell";
import { ActionPlansProvider } from "@/features/actionPlans/ActionPlanField";
import { AuthGate } from "@/features/auth/AuthGate";

export default async function AppLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  await connection();
  const actionPlansEnabled = isActionPlansEnabled();
  return (
    <AuthGate>
      <ActionPlansProvider value={actionPlansEnabled}>
        <AppShell
          painelGestorEnabled={isPainelGestorEnabled()}
          backupModuleEnabled={isBackupModuleEnabled()}
          actionPlansEnabled={actionPlansEnabled}
        >
          {children}
        </AppShell>
      </ActionPlansProvider>
    </AuthGate>
  );
}


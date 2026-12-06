import { connection } from "next/server";

import { SourceBalancesClient } from "@/features/reports/sourceBalances/SourceBalancesClient";
import { isActionPlansEnabled } from "@/lib/featureFlags.server";

export default async function SourceBalancesPage() {
  await connection();
  return <SourceBalancesClient actionPlansEnabled={isActionPlansEnabled()} />;
}

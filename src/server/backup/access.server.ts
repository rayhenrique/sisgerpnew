import { NextResponse } from "next/server";

import { isBackupModuleEnabled } from "@/lib/featureFlags.server";
import { getSupabaseServiceRoleClient } from "@/lib/supabase/server";

export function backupDisabledResponse() {
  if (isBackupModuleEnabled()) return null;

  return NextResponse.json(
    { message: "Recurso indisponível" },
    { status: 404, headers: { "Cache-Control": "private, no-store" } },
  );
}

export function getBackupServiceRoleClient() {
  if (!isBackupModuleEnabled()) throw new Error("Módulo de backup desativado");

  return getSupabaseServiceRoleClient();
}

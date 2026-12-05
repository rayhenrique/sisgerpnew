import { NextRequest } from "next/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { getSupabaseServiceRoleClient } from "@/lib/supabase/server";
import { getActorFromRequest } from "@/server/admin/usersService";
import type { BackupData } from "@/server/backup/models/types";
import { restoreService } from "@/server/backup/services/restoreService";
import { retentionService } from "@/server/backup/services/retentionService";
import { storageService } from "@/server/backup/services/storageService";

import * as backups from "../route";
import * as backup from "../[id]/route";
import * as download from "../[id]/download/route";
import * as restore from "../[id]/restore/route";
import * as schedules from "../schedules/route";
import * as tables from "../tables/route";
import * as retention from "../cron/apply-retention/route";
import * as executeSchedules from "../cron/execute-schedules/route";

vi.mock("@/lib/supabase/server", () => ({ getSupabaseServiceRoleClient: vi.fn() }));
vi.mock("@/server/admin/usersService", () => ({ getActorFromRequest: vi.fn() }));

type Route = (
  request: NextRequest,
  context: { params: Promise<{ id: string }> },
) => Promise<Response>;

const endpoints: [string, string, Route][] = [
  ["GET", "", backups.GET],
  ["POST", "", backups.POST],
  ["GET", "/example", backup.GET],
  ["DELETE", "/example", backup.DELETE],
  ["GET", "/example/download", download.GET],
  ["POST", "/example/restore", restore.POST],
  ["GET", "/schedules", schedules.GET],
  ["POST", "/schedules", schedules.POST],
  ["PUT", "/schedules", schedules.PUT],
  ["DELETE", "/schedules", schedules.DELETE],
  ["GET", "/tables", tables.GET],
  ["POST", "/cron/apply-retention", retention.POST],
  ["POST", "/cron/execute-schedules", executeSchedules.POST],
];

describe("Suspensão das operações de backup", () => {
  beforeEach(() => vi.clearAllMocks());
  afterEach(() => vi.unstubAllEnvs());

  it.each(endpoints)("bloqueia %s /api/backup%s antes de autenticar ou acessar Supabase", async (method, path, handler) => {
    vi.stubEnv("ENABLE_BACKUP_MODULE", undefined);
    vi.stubEnv("CRON_SECRET", "test-cron");
    const request = new NextRequest("http://localhost/api/backup" + path, {
      method,
      headers: { Authorization: "Bearer test-cron" },
    });

    const response = await handler(request, { params: Promise.resolve({ id: "example" }) });

    expect(response.status).toBe(404);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(getActorFromRequest).not.toHaveBeenCalled();
    expect(getSupabaseServiceRoleClient).not.toHaveBeenCalled();
  });

  it("bloqueia operações destrutivas chamadas diretamente nos serviços", async () => {
    vi.stubEnv("ENABLE_BACKUP_MODULE", "false");

    await expect(restoreService.importTables(null, {} as BackupData)).rejects.toThrow("Módulo de backup desativado");
    await expect(retentionService.deleteExpiredBackups([])).rejects.toThrow("Módulo de backup desativado");
    await expect(storageService.deleteBackup("default", "example")).rejects.toThrow("Módulo de backup desativado");
    expect(getSupabaseServiceRoleClient).not.toHaveBeenCalled();
  });
});

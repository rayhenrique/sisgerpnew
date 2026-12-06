import { beforeEach, describe, expect, it, vi } from "vitest";

const { actor, rpc, client, flag } = vi.hoisted(() => ({
  actor: vi.fn(), rpc: vi.fn(), client: vi.fn(), flag: vi.fn(),
}));
vi.mock("@/server/admin/usersService", () => ({ getActorFromRequest: actor }));
vi.mock("@/lib/supabase/server", () => ({ getSupabaseServerClientWithAuth: client }));
vi.mock("@/lib/featureFlags.server", () => ({ isActionPlansEnabled: flag }));

import { GET } from "./route";

const endpoint = "http://localhost/api/reports/source-balances?start=2026-01-01&end=2026-01-31";
const request = (query = "") => new Request(endpoint + query, { headers: { authorization: "Bearer fixture" } });

beforeEach(() => {
  vi.resetAllMocks();
  actor.mockResolvedValue({ role: "operator", active: true });
  client.mockReturnValue({ rpc });
  flag.mockReturnValue(false);
});

describe("API de saldos por fonte", () => {
  it("bloqueia conta sem sessão ou inativa antes da consulta", async () => {
    actor.mockResolvedValueOnce(null).mockResolvedValueOnce({ active: false });
    expect((await GET(request())).status).toBe(401);
    expect((await GET(request())).status).toBe(403);
    expect(client).not.toHaveBeenCalled();
  });

  it("bloqueia o filtro de plano com a flag desativada", async () => {
    expect((await GET(request("&plan=00000000-0000-4000-8000-000000000020"))).status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("consulta com o token do operador e repassa os filtros aplicados", async () => {
    flag.mockReturnValue(true);
    rpc.mockResolvedValue({ data: { rows: [] }, error: null });
    const response = await GET(request("&source=unassigned&category=16&classification=17&plan=00000000-0000-4000-8000-000000000020&previous=false&negative=true&detail=unassigned&page=3"));
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(client).toHaveBeenCalledWith("fixture");
    expect(rpc).toHaveBeenCalledWith("source_balance_report", {
      start_on: "2026-01-01", end_on: "2026-01-31", source_filter: "unassigned",
      category_filter: "16", classification_filter: "17", plan_filter: "00000000-0000-4000-8000-000000000020",
      negative_only: true, include_previous: false, allow_plans: true, selected_source: "unassigned", page_number: 3,
    });
  });

  it("falha sem expor detalhes do banco quando a migration ainda não foi aplicada", async () => {
    rpc.mockResolvedValue({ error: { code: "PGRST202", message: "schema internal fixture" } });
    const response = await GET(request());
    expect(response.status).toBe(503);
    expect(await response.json()).toEqual({ message: "Não foi possível consultar os saldos por fonte." });
  });
});

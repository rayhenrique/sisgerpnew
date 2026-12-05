import { afterEach, describe, expect, it, vi } from "vitest";
import { PDFDocument } from "pdf-lib";
import { getSupabaseServerClientWithAuth } from "@/lib/supabase/server";
import { GET, POST } from "@/app/api/action-plans/route";
import { getPrimaryNav } from "@/components/app/nav";
import { getActorFromRequest } from "@/server/admin/usersService";
import { actionPlanReportRows, renderActionPlanReport } from "@/server/actionPlans/report";
import { formatPlanMoney, type PlanDetails } from "./model";

vi.mock("@/lib/supabase/server", () => ({ getSupabaseServerClientWithAuth: vi.fn() }));
vi.mock("@/server/admin/usersService", () => ({ getActorFromRequest: vi.fn() }));
afterEach(() => vi.unstubAllEnvs());

const plan: PlanDetails = {
  id: "plan", code: "A", name: "Plano teste", description: "", objective: "", department: "Setor",
  status: "planejado", notes: "", start_date: "2026-01-01", end_date: "2026-12-31", goal: "20.00",
  income: "0.29", spent: "11.01", balance: "-10.72", remaining: "19.71",
  funding_percent: "1.45", consumption_percent: null, monthly: [], categories: [], classifications: [],
};

describe("Plano de Ação", () => {
  it("bloqueia leitura e escrita antes da autenticação quando a flag está desligada", async () => {
    vi.stubEnv("ENABLE_ACTION_PLANS", "false");
    const request = new Request("http://localhost/api/action-plans");
    expect((await GET(request)).status).toBe(404);
    expect((await POST(request)).status).toBe(404);
    expect(getActorFromRequest).not.toHaveBeenCalled();
    expect(getPrimaryNav().some(({ href }) => href === "/plano-de-acao")).toBe(false);
  });

  it("mostra o menu habilitado e exige autenticação", async () => {
    vi.stubEnv("ENABLE_ACTION_PLANS", "true");
    vi.mocked(getActorFromRequest).mockResolvedValueOnce(null);
    expect(getPrimaryNav(false, true).some(({ href }) => href === "/plano-de-acao")).toBe(true);
    expect((await GET(new Request("http://localhost/api/action-plans"))).status).toBe(401);
  });

  it("consulta a página seguinte ao milésimo lançamento sem truncar o total", async () => {
    vi.stubEnv("ENABLE_ACTION_PLANS", "true");
    vi.mocked(getActorFromRequest).mockResolvedValueOnce({
      id: "operator", role: "operator", active: true, name: null, email: null,
    });
    const range = vi.fn().mockResolvedValue({ data: [{ id: 1101 }], count: 1101, error: null });
    const order = vi.fn().mockReturnThis();
    const eq = vi.fn().mockReturnThis();
    const select = vi.fn().mockReturnThis();
    const from = vi.fn().mockReturnValue({ order, eq, select, range });
    vi.mocked(getSupabaseServerClientWithAuth).mockReturnValueOnce(
      { from } as unknown as ReturnType<typeof getSupabaseServerClientWithAuth>,
    );
    const response = await GET(new Request(
      "http://localhost/api/action-plans?view=entries&kind=expenses&page=45&plan=00000000-0000-4000-8000-000000000001",
      { headers: { Authorization: "Bearer fixture" } },
    ));
    expect(await response.json()).toEqual({ items: [{ id: 1101 }], total: 1101 });
    expect(range).toHaveBeenCalledWith(1100, 1124);
  });

  it("preserva valores exatos e gera PDF e Excel", async () => {
    expect(formatPlanMoney("99999999999999.99")).toBe("R$ 99.999.999.999.999,99");
    expect(actionPlanReportRows(plan)).toContainEqual(["Saldo gerencial", "-R$ 10,72"]);
    const pdf = await renderActionPlanReport({ ...plan, description: "W".repeat(4000) }, "pdf");
    expect((await PDFDocument.load(pdf)).getPageCount()).toBeGreaterThan(1);
    const excel = await renderActionPlanReport(plan, "xlsx");
    expect(Buffer.from(pdf).subarray(0, 4).toString()).toBe("%PDF");
    expect(Buffer.from(excel).subarray(0, 2).toString()).toBe("PK");
  });
});

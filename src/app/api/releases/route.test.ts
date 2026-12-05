import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getUser: vi.fn(),
  getProfile: vi.fn(),
  eq: vi.fn(),
  upsert: vi.fn(),
  releases: ["1.2.0", "1.1.0"].map((version) => ({
    version,
    notes: [{ category: "melhorias", text: "Mais facilidade para consultar seus registros." }],
  })),
}));

vi.mock("@/features/releases/catalog", () => ({ deployedReleases: mocks.releases }));
vi.mock("@/lib/supabase/server", () => ({
  getSupabaseServerClientWithAuth: () => ({
    auth: { getUser: mocks.getUser },
    from: (table: string) => ({
      select: () => ({
        eq: table === "profiles" ? () => ({ maybeSingle: mocks.getProfile }) : mocks.eq,
      }),
    }),
  }),
  getSupabaseServiceRoleClient: () => ({ from: () => ({ upsert: mocks.upsert }) }),
}));

import { GET, POST } from "./route";

function request(body?: object) {
  return new Request("http://localhost/api/releases", {
    headers: { Authorization: "Bearer signed-token" },
    method: body ? "POST" : "GET",
    body: body ? JSON.stringify(body) : undefined,
  });
}

beforeEach(() => {
  vi.resetAllMocks();
  mocks.getUser.mockResolvedValue({ data: { user: { id: "user-a" } }, error: null });
  mocks.eq.mockResolvedValue({ data: [], error: null });
  mocks.getProfile.mockResolvedValue({ data: { active: true }, error: null });
  mocks.upsert.mockResolvedValue({ error: null });
});

describe("novidades autenticadas", () => {
  it("agrupa todas as releases acumuladas para um novo usuário sem gravar confirmações", async () => {
    const response = await GET(request());
    expect(await response.json()).toEqual({ releases: mocks.releases });
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(mocks.getUser).toHaveBeenCalledWith("signed-token");
    expect(mocks.eq).toHaveBeenCalledWith("user_id", "user-a");
    expect(mocks.upsert).not.toHaveBeenCalled();
  });

  it.each([null, { active: false }])("rejeita perfil ausente ou inativo (%j)", async (profile) => {
    mocks.getProfile.mockResolvedValue({ data: profile, error: null });
    expect((await GET(request())).status).toBe(401);
    expect((await POST(request({ versions: ["1.2.0"] }))).status).toBe(401);
    expect(mocks.eq).not.toHaveBeenCalled();
    expect(mocks.upsert).not.toHaveBeenCalled();
  });

  it("filtra cada versão confirmada e devolve lista vazia quando tudo foi visto", async () => {
    mocks.eq.mockResolvedValueOnce({ data: [{ version: "1.2.0" }], error: null });
    expect(await (await GET(request())).json()).toEqual({ releases: [mocks.releases[1]] });
    mocks.eq.mockResolvedValueOnce({ data: mocks.releases, error: null });
    expect(await (await GET(request())).json()).toEqual({ releases: [] });
  });

  it("pula a persistência se a versão implantada não tem novidades publicadas", async () => {
    vi.resetModules();
    vi.doMock("@/features/releases/catalog", () => ({ deployedReleases: [] }));
    try {
      const { GET: getWithoutCatalog } = await import("./route");
      expect(await (await getWithoutCatalog(request())).json()).toEqual({ releases: [] });
      expect(mocks.eq).not.toHaveBeenCalled();
    } finally {
      vi.doUnmock("@/features/releases/catalog");
    }
  });

  it("grava confirmação explícita e idempotente com a identidade autenticada", async () => {
    const confirmation = { versions: ["1.2.0", "1.1.0"] };
    expect((await POST(request(confirmation))).status).toBe(204);
    expect(mocks.upsert).toHaveBeenCalledWith([
      { user_id: "user-a", version: "1.2.0" },
      { user_id: "user-a", version: "1.1.0" },
    ], { onConflict: "user_id,version", ignoreDuplicates: true });
    mocks.getUser.mockResolvedValue({ data: { user: { id: "user-b" } }, error: null });
    expect((await POST(request({ versions: ["1.2.0", "1.2.0"] }))).status).toBe(204);
    expect(mocks.upsert.mock.lastCall?.[0]).toEqual([{ user_id: "user-b", version: "1.2.0" }]);
  });

  it("rejeita versões futuras, desconhecidas ou inválidas e identidade fornecida pelo cliente", async () => {
    for (const body of [
      { versions: ["1.2.0", "1.3.0"] },
      { versions: ["1.0.0"] },
      { versions: ["01.2.0"] },
      { versions: ["1.1.0"], user_id: "user-b" },
    ]) {
      expect((await POST(request(body))).status).toBe(400);
    }
    expect(mocks.upsert).not.toHaveBeenCalled();
  });

  it("falha de forma recuperável em leituras e gravações e recusa sessão inválida", async () => {
    mocks.eq.mockResolvedValue({ data: null, error: { message: "erro interno" } });
    mocks.upsert.mockRejectedValue(new Error("erro interno"));
    expect((await GET(request())).status).toBe(503);
    const response = await POST(request({ versions: ["1.2.0"] }));
    expect(response.status).toBe(503);
    expect(await response.json()).toEqual({ message: "Novidades temporariamente indisponíveis." });
    mocks.getUser.mockResolvedValue({ data: { user: null }, error: {} });
    expect((await POST(request({ versions: ["1.2.0"] }))).status).toBe(401);
  });
});

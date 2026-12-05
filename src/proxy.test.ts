import { NextRequest } from "next/server";
import { unstable_doesMiddlewareMatch } from "next/experimental/testing/server";
import { afterEach, describe, expect, it, vi } from "vitest";

import { getPageTitle, getPrimaryNav } from "@/components/app/nav";
import { config, proxy } from "./proxy";

afterEach(() => vi.unstubAllEnvs());

describe("Painel do Gestor", () => {
  it.each([undefined, "", "false", "1", "TRUE"])("oculta e redireciona com a flag %s", (flag) => {
    vi.stubEnv("ENABLE_PAINEL_GESTOR", flag);
    const result = proxy(new NextRequest("http://localhost/painel-gestor/consulta"));
    expect(result.status).toBe(307);
    expect(result.headers.get("location")).toBe("http://localhost/dashboard");
    expect(result.headers.get("cache-control")).toBe("private, no-store");
    expect(getPrimaryNav().some(({ href }) => href === "/painel-gestor")).toBe(false);
    expect(getPageTitle("/painel-gestor/consulta")).toBe("SISGERP");
  });

  it("libera a rota e o item de menu quando a configuração está habilitada", () => {
    vi.stubEnv("ENABLE_PAINEL_GESTOR", "true");
    expect(proxy(new NextRequest("http://localhost/painel-gestor")).headers.get("x-middleware-next")).toBe("1");
    expect(getPrimaryNav(true).some(({ href }) => href === "/painel-gestor")).toBe(true);
    expect(getPageTitle("/painel-gestor/consulta", true)).toBe("Painel Gestor");
    expect(getPrimaryNav().some(({ href }) => href === "/dashboard")).toBe(true);
  });

  it("aplica o bloqueio à página e subrotas e mantém as rotas compartilhadas", () => {
    const matches = (url: string) => unstable_doesMiddlewareMatch({ config, nextConfig: {}, url });
    expect(matches("/painel-gestor")).toBe(true);
    expect(matches("/painel-gestor/consulta")).toBe(true);
    expect(matches("/painel-gestor-outro")).toBe(false);
    expect(matches("/dashboard")).toBe(false);
    expect(matches("/api/dashboard/overview")).toBe(false);
  });
});

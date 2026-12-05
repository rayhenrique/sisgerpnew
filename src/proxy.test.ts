import { NextRequest } from "next/server";
import { unstable_doesMiddlewareMatch } from "next/experimental/testing/server";
import { afterEach, describe, expect, it, vi } from "vitest";

import { getAdminNav, getPageTitle, getPrimaryNav } from "@/components/app/nav";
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

describe("Módulo de backup", () => {
  it.each([undefined, "false", "TRUE"])("oculta e redireciona com a flag %s", (flag) => {
    vi.stubEnv("ENABLE_BACKUP_MODULE", flag);
    vi.stubEnv("ENABLE_PAINEL_GESTOR", "true");

    for (const path of ["/backup", "/backup/consulta"]) {
      const result = proxy(new NextRequest("http://localhost" + path));
      expect(result.status).toBe(307);
      expect(result.headers.get("location")).toBe("http://localhost/dashboard");
      expect(result.headers.get("cache-control")).toBe("private, no-store");
    }

    expect(getAdminNav().map(({ href }) => href)).toEqual(["/admin/usuarios", "/admin/auditoria"]);
    expect(getPageTitle("/backup")).toBe("SISGERP");
  });

  it("mantém a configuração do backup independente do Painel do Gestor", () => {
    vi.stubEnv("ENABLE_BACKUP_MODULE", "true");
    vi.stubEnv("ENABLE_PAINEL_GESTOR", "false");

    expect(proxy(new NextRequest("http://localhost/backup")).headers.get("x-middleware-next")).toBe("1");
    expect(proxy(new NextRequest("http://localhost/painel-gestor")).status).toBe(307);
    expect(getAdminNav(true).some(({ href }) => href === "/backup")).toBe(true);
    expect(getPageTitle("/backup", false, true)).toBe("Backups");
  });

  it("inclui subrotas de backup e preserva rotas compartilhadas", () => {
    const matches = (url: string) => unstable_doesMiddlewareMatch({ config, nextConfig: {}, url });
    expect(matches("/backup")).toBe(true);
    expect(matches("/backup/consulta")).toBe(true);
    expect(matches("/backup-outro")).toBe(false);
    expect(matches("/api/reports/jobs")).toBe(false);
  });
});

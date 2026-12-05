import { NextResponse, type NextRequest } from "next/server";

import { isActionPlansEnabled, isBackupModuleEnabled, isPainelGestorEnabled } from "@/lib/featureFlags.server";

export function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  if (pathname === "/plano-de-acao" || pathname.startsWith("/plano-de-acao/")) {
    if (isActionPlansEnabled()) return NextResponse.next();
    return new NextResponse("Recurso indisponível.", { status: 404, headers: { "Cache-Control": "private, no-store" } });
  }
  const backupPage = pathname === "/backup" || pathname.startsWith("/backup/");
  if (backupPage ? isBackupModuleEnabled() : isPainelGestorEnabled()) {
    return NextResponse.next();
  }

  const response = NextResponse.redirect(new URL("/dashboard", request.url));
  response.headers.set("Cache-Control", "private, no-store");
  return response;
}

export const config = {
  matcher: ["/painel-gestor/:path*", "/backup/:path*", "/plano-de-acao/:path*"],
};

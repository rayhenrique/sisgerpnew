import { NextResponse, type NextRequest } from "next/server";

import { isPainelGestorEnabled } from "@/lib/featureFlags.server";

export function proxy(request: NextRequest) {
  if (isPainelGestorEnabled()) return NextResponse.next();

  const response = NextResponse.redirect(new URL("/dashboard", request.url));
  response.headers.set("Cache-Control", "private, no-store");
  return response;
}

export const config = {
  matcher: "/painel-gestor/:path*",
};

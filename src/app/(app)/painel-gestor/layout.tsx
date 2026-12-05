import { redirect } from "next/navigation";

import { isPainelGestorEnabled } from "@/lib/featureFlags.server";

export default function PainelGestorLayout({ children }: { children: React.ReactNode }) {
  if (!isPainelGestorEnabled()) redirect("/dashboard");

  return children;
}

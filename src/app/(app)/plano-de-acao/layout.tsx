import { notFound } from "next/navigation";
import { connection } from "next/server";
import { isActionPlansEnabled } from "@/lib/featureFlags.server";

export default async function ActionPlansLayout({ children }: { children: React.ReactNode }) {
  await connection();
  if (!isActionPlansEnabled()) notFound();
  return children;
}

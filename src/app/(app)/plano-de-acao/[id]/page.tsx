import { notFound } from "next/navigation";
import { ActionPlanDetail } from "@/features/actionPlans/ActionPlansClient";

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[a-f0-9-]{36}$/i.test(id)) notFound();
  return <ActionPlanDetail id={id} />;
}

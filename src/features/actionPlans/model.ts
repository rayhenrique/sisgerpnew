export const actionPlanStatuses = {
  planejado: "Planejado",
  em_andamento: "Em andamento",
  concluido: "Concluído",
  suspenso: "Suspenso",
  cancelado: "Cancelado",
} as const;

export type PlanStatus = keyof typeof actionPlanStatuses;
export type EntryKind = "revenues" | "expenses";

export type PlanInput = {
  code: string;
  name: string;
  description: string;
  objective: string;
  department: string;
  start_date: string;
  end_date: string;
  goal: string | null;
  notes: string;
  status: PlanStatus;
};

export type ActionPlan = Omit<PlanInput, "goal"> & {
  id: string;
  goal: string | number | null;
  income: string;
  spent: string;
  balance: string;
  remaining: string | null;
  funding_percent: string | null;
  consumption_percent: string | null;
};

export type PlanDetails = ActionPlan & {
  monthly: { month: string; income: string; spent: string }[];
  categories: { id: string | null; name: string; amount: string }[];
  classifications: { id: string | null; name: string; amount: string }[];
};

export type PlanEntry = {
  id: string;
  entry_id?: string;
  attached_plan?: string | null;
  description: string;
  date: string;
  amount: string | number;
};

export type PlanEvent = {
  id: string;
  actor_id: string | null;
  db_role: string;
  operation: "INSERT" | "UPDATE" | "DELETE";
  resource: "plan" | "link";
  recorded_at: string;
  old_values: Record<string, unknown> | null;
  new_values: Record<string, unknown> | null;
};

export function formatPlanMoney(value: string | number | null) {
  if (value === null) return "—";
  const match = /^(-?)(\d+)(?:\.(\d{1,2}))?$/.exec(String(value));
  if (!match) return "—";
  const [, sign, whole, fraction = ""] = match;
  return sign + "R$ " + whole.replace(/\B(?=(\d{3})+(?!\d))/g, ".") + "," + fraction.padEnd(2, "0");
}

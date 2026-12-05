import { getSupabaseBrowserClient } from "@/lib/supabase/browser";
import type {
  ExpenseClassification,
  StatusFilter,
} from "@/features/expenseClassifications/types";

function wrapSupabaseError(error: { message: string; code?: string; details?: string | null; hint?: string | null }) {
  const err = new Error(error.message);
  (err as unknown as { code?: string }).code = error.code;
  (err as unknown as { details?: string | null }).details = error.details ?? null;
  (err as unknown as { hint?: string | null }).hint = error.hint ?? null;
  return err;
}

export type ExpenseClassificationsQuery = {
  search?: string;
  status?: StatusFilter;
  page?: number;
  pageSize?: number;
};

export type ExpenseClassificationsPageResult = {
  rows: ExpenseClassification[];
  totalCount: number;
};

export async function fetchExpenseClassifications(
  query: ExpenseClassificationsQuery
): Promise<ExpenseClassificationsPageResult> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const pageSize = Math.min(Math.max(query.pageSize ?? 20, 1), 200);
  const page = Math.max(query.page ?? 1, 1);
  const from = (page - 1) * pageSize;
  const to = from + pageSize - 1;

  let q = supabase
    .from("expense_classifications")
    .select("id, name, code, description, active", { count: "exact" })
    .order("name", { ascending: true });

  const status = query.status ?? "all";
  if (status === "active") q = q.eq("active", true);
  if (status === "inactive") q = q.eq("active", false);

  const search = (query.search ?? "").trim();
  if (search.length > 0) {
    const escaped = search.replaceAll(",", " ");
    q = q.or(`name.ilike.%${escaped}%,code.ilike.%${escaped}%`);
  }

  const { data, error, count } = await q.range(from, to);
  if (error) throw wrapSupabaseError(error);

  const rows = (data ?? []) as Array<Record<string, unknown>>;

  return {
    rows: rows.map((r) => {
      return {
        id: String(r.id),
        name: String(r.name ?? ""),
        code: r.code == null ? null : String(r.code),
        description: r.description == null ? null : String(r.description),
        active: Boolean(r.active),
      } satisfies ExpenseClassification;
    }),
    totalCount: count ?? 0,
  };
}

export async function createExpenseClassification(input: {
  name: string;
  code?: string | null;
  description?: string | null;
  active?: boolean;
}): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const payload = {
    name: input.name,
    code: input.code ?? null,
    description: input.description ?? null,
    active: typeof input.active === "boolean" ? input.active : true,
  };

  const { error } = await supabase
    .from("expense_classifications")
    .insert(payload)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function updateExpenseClassification(
  id: string,
  input: {
    name: string;
    code?: string | null;
    description?: string | null;
    active?: boolean;
  }
): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const payload = {
    name: input.name,
    code: input.code ?? null,
    description: input.description ?? null,
    active: typeof input.active === "boolean" ? input.active : true,
  };

  const { error } = await supabase
    .from("expense_classifications")
    .update(payload)
    .eq("id", id)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function setExpenseClassificationActive(
  id: string,
  active: boolean
): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { error } = await supabase
    .from("expense_classifications")
    .update({ active })
    .eq("id", id)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function deleteExpenseClassification(id: string): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { error } = await supabase.from("expense_classifications").delete().eq("id", id);
  if (error) throw wrapSupabaseError(error);
}

export async function isExpenseClassificationInUse(id: string): Promise<boolean> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { count, error } = await supabase
    .from("expenses")
    .select("id", { count: "exact", head: true })
    .or(`classification_id.eq.${id},expense_classification_id.eq.${id}`);
  if (error) throw new Error(error.message);
  return (count ?? 0) > 0;
}

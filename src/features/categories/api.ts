import { getSupabaseBrowserClient } from "@/lib/supabase/browser";
import type { Category } from "@/features/categories/types";

function wrapSupabaseError(error: { message: string; code?: string; details?: string | null; hint?: string | null }) {
  const err = new Error(error.message);
  (err as unknown as { code?: string }).code = error.code;
  (err as unknown as { details?: string | null }).details = error.details ?? null;
  (err as unknown as { hint?: string | null }).hint = error.hint ?? null;
  return err;
}

export async function fetchCategories(): Promise<Category[]> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { data, error } = await supabase
    .from("categories")
    .select("id, name, type, parent_id, code, description, active, deleted_at")
    .is("deleted_at", null)
    .order("name", { ascending: true });

  if (error) throw new Error(error.message);

  const rows = (data ?? []) as Array<Record<string, unknown>>;
  return rows.map((r) => {
    const parent = r.parent_id;
    return {
      id: String(r.id),
      name: String(r.name ?? ""),
      type: r.type as Category["type"],
      parent_id: parent === null || parent === undefined ? null : String(parent),
      code: (r.code as string | null | undefined) ?? null,
      description: (r.description as string | null | undefined) ?? null,
      active: (r.active as boolean | null | undefined) ?? true,
      deleted_at: (r.deleted_at as string | null | undefined) ?? null,
    } satisfies Category;
  });
}

export async function createCategory(input: {
  name: string;
  type: Category["type"];
  parentId: string | null;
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
    type: input.type,
    parent_id: input.parentId,
    code: input.code ?? null,
    description: input.description ?? null,
    active: typeof input.active === "boolean" ? input.active : true,
  };

  const { error } = await supabase
    .from("categories")
    .insert(payload)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function updateCategory(id: string, input: {
  name: string;
  type: Category["type"];
  parentId: string | null;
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
    type: input.type,
    parent_id: input.parentId,
    code: input.code ?? null,
    description: input.description ?? null,
    active: typeof input.active === "boolean" ? input.active : true,
  };

  const { error } = await supabase
    .from("categories")
    .update(payload)
    .eq("id", id)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function setCategoryActive(id: string, active: boolean): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { error } = await supabase
    .from("categories")
    .update({ active })
    .eq("id", id)
    .select("id")
    .single();
  if (error) throw wrapSupabaseError(error);
}

export async function deleteCategory(id: string): Promise<void> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const { error } = await supabase.from("categories").delete().eq("id", id);
  if (error) throw wrapSupabaseError(error);
}

export async function isCategoryInUse(id: string): Promise<boolean> {
  const supabase = getSupabaseBrowserClient();
  if (!supabase) {
    throw new Error(
      "Supabase não configurado. Defina NEXT_PUBLIC_SUPABASE_URL e NEXT_PUBLIC_SUPABASE_ANON_KEY."
    );
  }

  const cols = ["source_id", "category_id", "fonte_id", "bloco_id", "grupo_id", "acao_id"];
  const or = cols.map((c) => `${c}.eq.${id}`).join(",");

  const { count: revCount, error: revErr } = await supabase
    .from("revenues")
    .select("id", { count: "exact", head: true })
    .or(or);
  if (revErr) throw new Error(revErr.message);
  if ((revCount ?? 0) > 0) return true;

  const { count: expCount, error: expErr } = await supabase
    .from("expenses")
    .select("id", { count: "exact", head: true })
    .or(or);
  if (expErr) throw new Error(expErr.message);
  return (expCount ?? 0) > 0;
}


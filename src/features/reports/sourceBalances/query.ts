import { z } from "zod";

const id = z.string().regex(/^[1-9][0-9]{0,18}$/).refine((value) => value.length < 19 || value <= "9223372036854775807");
const source = z.union([z.literal("unassigned"), id]);
export const sourceBalanceQuery = z.strictObject({
  start: z.iso.date(),
  end: z.iso.date(),
  source: z.union([z.literal("all"), source]).default("all"),
  category: z.union([z.literal(""), id]).default(""),
  classification: z.union([z.literal(""), id]).default(""),
  plan: z.union([z.literal(""), z.uuid()]).default(""),
  negative: z.enum(["true", "false"]).default("false").transform((value) => value === "true"),
  previous: z.enum(["true", "false"]).default("true").transform((value) => value === "true"),
  detail: source.optional(),
  page: z.coerce.number().int().min(1).max(1_000_000).default(1),
  format: z.enum(["pdf", "xlsx"]).optional(),
}).refine(({ start, end }) => start <= end && !start.startsWith("0000") && !end.startsWith("0000"));

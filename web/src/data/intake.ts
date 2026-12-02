import { supabase } from "./client";
import { ApiError, guard, workspaceAccount } from "./api";
import { consents } from "./consent";
import questions from "./intake-template.json";
export { questions };
export const statuses = {
  unanswered: "טרם נענה",
  answered: "נענה",
  follow_up: "לחזור לזה",
  not_applicable: "לא רלוונטי",
} as const;
export type Answer = { answer: string; status: keyof typeof statuses };
export type IntakeDocument = {
  template_version: 1;
  answers: Record<string, Answer>;
};
export type IntakeRecord = {
  patient_id: string;
  document: IntakeDocument | null;
  revision: string | null;
  created_at: string | null;
  updated_at: string | null;
};
export type Proposal = {
  question_id: string;
  kind: "fill" | "append" | "conflict";
  text: string;
  excerpt: string;
};
export const emptyIntake = (): IntakeDocument => ({
  template_version: 1,
  answers: {},
});
export const answerAt = (d: IntakeDocument, id: string): Answer =>
  d.answers[id] ?? { answer: "", status: "unanswered" };
export function validIntake(v: unknown): v is IntakeDocument {
  const d = v as IntakeDocument;
  return (
    !!d &&
    d.template_version === 1 &&
    !!d.answers &&
    typeof d.answers === "object" &&
    !Array.isArray(d.answers) &&
    Object.keys(d.answers).length <= 100 &&
    Object.entries(d.answers).every(
      ([id, a]) =>
        /^[a-z][a-z0-9_]{0,63}$/.test(id) &&
        !!a &&
        typeof a.answer === "string" &&
        a.answer.length <= 10000 &&
        Object.hasOwn(statuses, a.status),
    )
  );
}
export function proposalsFrom(v: unknown): Proposal[] {
  const p = (v as { proposals?: unknown })?.proposals;
  if (!Array.isArray(p) || p.length > 28) throw new ApiError("invalid");
  const seen = new Set<string>();
  return p.map((x) => {
    if (
      !x ||
      !questions.some((q) => q.id === x.question_id && !q.manual) ||
      seen.has(x.question_id) ||
      !["fill", "append", "conflict"].includes(x.kind) ||
      typeof x.text !== "string" ||
      !x.text.trim() ||
      x.text.length > 1500 ||
      typeof x.excerpt !== "string" ||
      !x.excerpt.trim() ||
      x.excerpt.length > 500
    )
      throw new ApiError("invalid");
    seen.add(x.question_id);
    return x as Proposal;
  });
}
export function applyProposal(
  d: IntakeDocument,
  snapshot: IntakeDocument,
  p: Proposal,
  text = p.text,
): IntakeDocument {
  const current = answerAt(d, p.question_id),
    old = answerAt(snapshot, p.question_id);
  if (JSON.stringify(current) !== JSON.stringify(old))
    throw new ApiError("intake_field_changed");
  if (
    p.kind === "conflict" ||
    questions.find((q) => q.id === p.question_id)?.manual ||
    current.status === "not_applicable" ||
    !text.trim() ||
    (p.kind === "fill" && current.answer.trim())
  )
    throw new ApiError("invalid");
  const answer =
    p.kind === "append"
      ? [current.answer, text.trim()].filter(Boolean).join("\n\n")
      : text.trim();
  if (answer.length > 10000) throw new ApiError("input_too_large");
  return {
    ...d,
    answers: {
      ...d.answers,
      [p.question_id]: {
        answer,
        status: current.status === "follow_up" ? "follow_up" : "answered",
      },
    },
  };
}
export function intakeBody(
  action: "load" | "save",
  patient: string,
  revision: string | null,
  document: IntakeDocument,
) {
  return {
    action,
    patient_id: patient.toLowerCase(),
    ...(action === "save" ? { expected_revision: revision, document } : {}),
  };
}
export async function intakeRequest(
  action: "load" | "save",
  patient: string,
  revision: string | null,
  document: IntakeDocument,
): Promise<IntakeRecord> {
  if (!validIntake(document)) throw new ApiError("invalid");
  const done = await guard(action === "save");
  const { data, error } = await supabase.functions.invoke("patient-intake", {
    body: intakeBody(action, patient, revision, document),
  });
  done();
  if (error) throw await intakeError(error);
  if (
    !data ||
    data.patient_id?.toLowerCase() !== patient.toLowerCase() ||
    (data.document !== null &&
      (!validIntake(data.document) ||
        typeof data.revision !== "string" ||
        !data.revision))
  )
    throw new ApiError("invalid");
  return data;
}
async function intakeError(error: any) {
  let code = "failed";
  try {
    const b = await error.context?.json();
    if (
      [
        "revision_conflict",
        "saved_summary_required",
        "saved_summaries_required",
        "invalid_request",
        "consent_required",
        "consent_unavailable",
        "input_too_large",
        "ai_allowance_or_rate_limit",
        "access_denied",
        "ai_access_denied",
      ].includes(b?.error)
    )
      code = b.error;
  } catch {}
  return new ApiError(code);
}
export const intakeEmptySummaryHint = "כדי לקבל הצעות, יש לשמור לפחות סיכום מפגש אחד.";
export const unansweredQuestions = (d: IntakeDocument) => questions.filter(q => answerAt(d,q.id).status !== "not_applicable" && !answerAt(d,q.id).answer.trim());
export function intakeSuggestionBody(patient: string, document: IntakeDocument) {
  if (!validIntake(document)) throw new ApiError("invalid");
  return { patient_id: patient.toLowerCase(), document };
}
export async function suggestIntake(
  patient: string,
  document: IntakeDocument,
  isCurrent: () => boolean = () => true,
): Promise<Proposal[]> {
  const payload = intakeSuggestionBody(patient, document);
  const owner = workspaceAccount();
  if (!owner) throw new ApiError("stale");
  const done = await guard();
  await consents.require(owner, "ai_data_sharing");
  done();
  if (!isCurrent()) throw new ApiError("stale");
  const { data, error } = await supabase.functions.invoke(
    "suggest-intake-answers",
    {
      body: payload,
    },
  );
  done();
  if (error) throw await intakeError(error);
  return proposalsFrom(data);
}
export function intakeMessage(error: unknown) {
  const code = (error as { code?: string })?.code;
  return (
    (
      {
        revision_conflict:
          "האינטייק השתנה במכשיר אחר. השינויים שלכם נשארו כאן.",
        saved_summary_required: "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.",
        saved_summaries_required: intakeEmptySummaryHint,
        invalid_request: "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.",
        session_required: "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.",
        intake_field_changed:
          "התשובה השתנתה מאז הבקשה. עיינו בה שוב ובקשו הצעות מחדש.",
        input_too_large: "הטקסט ארוך מדי. יש לקצר ולנסות שוב.",
        ai_allowance_or_rate_limit:
          "לא ניתן לקבל הצעות כרגע בגלל מגבלת שימוש. אפשר להמשיך ידנית ולנסות בהמשך.",
        access_denied: "אין הרשאה לפעולה זו.",
        ai_access_denied: "אין כרגע הרשאה להצעות AI.",
        consent_required: "נדרש אישור לשימוש בכלי AI.",
        consent_unavailable: "לא ניתן לבדוק את האישור כרגע. נסו שוב.",
      } as Record<string, string>
    )[code ?? ""] ?? "הפעולה לא הושלמה. השינויים נשארו כאן. אפשר לנסות שוב."
  );
}

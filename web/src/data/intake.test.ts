import { it, expect, vi } from "vitest";
vi.mock("./client", () => ({ supabase: {} }));
vi.mock("./api", () => ({
  ApiError: class extends Error {
    constructor(public code: string) {
      super(code);
    }
  },
  guard: vi.fn(),
  workspaceAccount: vi.fn(),
}));
vi.mock("./consent", () => ({ consents: {} }));
import {
  questions,
  emptyIntake,
  answerAt,
  applyProposal,
  proposalsFrom,
  intakeBody,
  validIntake,
  type Proposal,
} from "./intake";
const proposal: Proposal = {
  question_id: "reason_now",
  kind: "append",
  text: "מידע חדש",
  excerpt: "מקור סינתטי",
};
it("canonical template has 34 unique stable questions and six manual fields", () => {
  expect(questions).toHaveLength(34);
  expect(new Set(questions.map((q) => q.id)).size).toBe(34);
  expect(questions.filter((q) => q.manual)).toHaveLength(6);
});
it("partial document preserves answer independent of status and lowercases identity", () => {
  const d = emptyIntake();
  d.answers.reason_now = { answer: "נשמר לחזרה", status: "follow_up" };
  const body = intakeBody(
    "save",
    "ABCDEFAB-CDEF-4ABC-8DEF-ABCDEFABCDEF",
    null,
    d,
  );
  expect(body.patient_id).toBe("abcdefab-cdef-4abc-8def-abcdefabcdef");
  expect(body.expected_revision).toBeNull();
  expect(validIntake(JSON.parse(JSON.stringify(body.document)))).toBe(true);
  expect(answerAt(d, "occupation").status).toBe("unanswered");
  expect(intakeBody("load", "p", null, d)).not.toHaveProperty("session_id");
});
it("append preserves original and snapshot and does not save", () => {
  const d = emptyIntake();
  d.answers.reason_now = { answer: "התשובה המקורית", status: "follow_up" };
  const result = applyProposal(d, d, proposal);
  expect(result.answers.reason_now).toEqual({
    answer: "התשובה המקורית\n\nמידע חדש",
    status: "follow_up",
  });
  expect(d.answers.reason_now.answer).toBe("התשובה המקורית");
  expect(result).not.toHaveProperty("revision");
});
it("fill only fills a blank field; conflict and manual questions never auto-apply", () => {
  const d = emptyIntake();
  expect(
    applyProposal(d, d, { ...proposal, kind: "fill" }).answers.reason_now
      .answer,
  ).toBe(proposal.text);
  expect(() =>
    applyProposal(d, d, { ...proposal, kind: "conflict" }),
  ).toThrow();
  expect(() =>
    applyProposal(d, d, {
      ...proposal,
      question_id: "patient_words",
      kind: "fill",
    }),
  ).toThrow();
  expect(() =>
    proposalsFrom({
      proposals: [{ ...proposal, question_id: "risk_to_self" }],
    }),
  ).toThrow();
});
it("changed text or status requires review again", () => {
  const d = emptyIntake();
  const changed = {
    ...d,
    answers: { reason_now: { answer: "נערך", status: "answered" as const } },
  };
  expect(() => applyProposal(changed, d, proposal)).toThrow(
    "intake_field_changed",
  );
  expect(() =>
    applyProposal(
      {
        ...d,
        answers: { reason_now: { answer: "", status: "not_applicable" } },
      },
      d,
      proposal,
    ),
  ).toThrow();
});

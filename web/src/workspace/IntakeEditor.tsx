import { useEffect, useRef, useState } from "react";
import { useAuth } from "../auth/Auth";
import { useWrite } from "../ui/hooks";
import {
  questions,
  statuses,
  answerAt,
  emptyIntake,
  intakeRequest,
  suggestIntake,
  applyProposal,
  intakeMessage,
  type IntakeDocument,
  type IntakeRecord,
  type Proposal,
} from "../data/intake";
import "./intake.css";
export function IntakeEditor({
  patient,
  session,
  hasSummary,
  visible,
  onDirty,
}: {
  patient: string;
  session?: string;
  hasSummary: boolean;
  visible: boolean;
  onDirty: (v: boolean) => void;
}) {
  const { session: auth } = useAuth(),
    write = useWrite(),
    owner = auth?.user.id;
  const [record, setRecord] = useState<IntakeRecord>(),
    [draft, setDraft] = useState(emptyIntake),
    [loaded, setLoaded] = useState(false),
    [busy, setBusy] = useState(false),
    [error, setError] = useState(""),
    [success, setSuccess] = useState(""),
    [section, setSection] = useState(questions[0].section),
    [open, setOpen] = useState(false),
    [proposals, setProposals] = useState<Proposal[]>([]),
    [snapshot, setSnapshot] = useState<IntakeDocument>(),
    [aiDone, setAiDone] = useState(false),
    [conflict, setConflict] = useState(false);
  const generation = useRef(0),
    identity = useRef("");
  identity.current = `${owner}|${patient}|${session}`;
  const dirty =
    loaded &&
    JSON.stringify(draft) !== JSON.stringify(record?.document ?? emptyIntake());
  useEffect(() => onDirty(dirty), [dirty, onDirty]);
  useEffect(() => {
    generation.current++;
    setBusy(false);
    setProposals([]);
    setAiDone(false);
    return () => {
      generation.current++;
    };
  }, [owner, patient, session]);
  async function run(action: "load" | "save") {
    const g = generation.current,
      key = identity.current;
    setBusy(true);
    setError("");
    setSuccess("");
    try {
      const r = await intakeRequest(
        action,
        patient,
        record?.revision ?? null,
        draft,
      );
      if (g !== generation.current || key !== identity.current) return;
      setRecord(r);
      setDraft(r.document ?? emptyIntake());
      setLoaded(true);
      setConflict(false);
      setProposals([]);
      setAiDone(false);
      if (action === "save") setSuccess("האינטייק נשמר");
    } catch (e) {
      if (g === generation.current) {
        setError(intakeMessage(e));
        setConflict((e as { code?: string }).code === "revision_conflict");
      }
    } finally {
      if (g === generation.current) setBusy(false);
    }
  }
  useEffect(() => {
    setLoaded(false);
    setDraft(emptyIntake());
    setRecord(undefined);
    void run("load");
  }, [owner, patient, session]);
  async function suggest() {
    const g = generation.current,
      key = identity.current,
      d = draft;
    setBusy(true);
    setError("");
    setProposals([]);
    setAiDone(false);
    try {
      const p = await suggestIntake(
        patient,
        session!,
        d,
        () => g === generation.current && key === identity.current,
      );
      if (g === generation.current && key === identity.current) {
        setSnapshot(d);
        setProposals(p);
        setAiDone(true);
      }
    } catch (e) {
      if (g === generation.current) setError(intakeMessage(e));
    } finally {
      if (g === generation.current) setBusy(false);
    }
  }
  function apply(p: Proposal, text: string) {
    try {
      setDraft(applyProposal(draft, snapshot!, p, text));
      setProposals(proposals.filter((x) => x !== p));
      setSuccess("");
    } catch (e) {
      setError(intakeMessage(e));
    }
  }
  return (
    <section className="intake" hidden={!visible} aria-label="שאלות אינטייק">
      <div className="intake-toolbar">
        <div>
          <h2>שאלות אינטייק</h2>
          <p className="muted">אפשר להמשיך מאותה נקודה בכל מפגש אינטייק.</p>
        </div>
        <button
          type="button"
          disabled={!write || busy || !loaded || conflict}
          onClick={() => void run("save")}
        >
          {busy ? "טוען…" : "שמירה"}
        </button>
      </div>
      {error && (
        <div role="alert" className="error">
          <p>{error}</p>
          <button
            type="button"
            disabled={busy}
            onClick={() => {
              if (
                !dirty ||
                confirm("לטעון את הגרסה השמורה במקום השינויים כאן?")
              )
                void run("load");
            }}
          >
            {conflict ? "טעינת הגרסה העדכנית" : "טעינה מחדש"}
          </button>
        </div>
      )}
      {success && <p role="status">{success}</p>}
      {loaded && (
        <>
          <nav className="intake-sections" aria-label="נושאי האינטייק">
            {[...new Set(questions.map((q) => q.section))].map((s) => (
              <button
                type="button"
                key={s}
                aria-pressed={!open && section === s}
                onClick={() => {
                  setSection(s);
                  setOpen(false);
                }}
              >
                {s}
              </button>
            ))}
            <button
              type="button"
              aria-pressed={open}
              onClick={() => setOpen(true)}
            >
              נושאים פתוחים
            </button>
          </nav>
          {hasSummary && session && (
            <button
              type="button"
              className="secondary"
              disabled={busy || !write}
              onClick={() => void suggest()}
            >
              הציעו תשובות מהסיכום
            </button>
          )}
          {aiDone && proposals.length === 0 && (
            <p role="status">אין הצעות נוספות לבדיקה</p>
          )}
          <h3>{open ? "נושאים פתוחים" : section}</h3>
          {questions
            .filter((q) =>
              open
                ? ["unanswered", "follow_up"].includes(
                    answerAt(draft, q.id).status,
                  )
                : q.section === section,
            )
            .map((q) => {
              const a = answerAt(draft, q.id);
              return (
                <div className="intake-question" key={q.id}>
                  <label htmlFor={`intake-${q.id}`}>{q.label}</label>
                  <textarea
                    id={`intake-${q.id}`}
                    value={a.answer}
                    disabled={!write || busy}
                    maxLength={10000}
                    rows={3}
                    onChange={(e) => {
                      setDraft({
                        ...draft,
                        answers: {
                          ...draft.answers,
                          [q.id]: { ...a, answer: e.target.value },
                        },
                      });
                      setSuccess("");
                    }}
                  />
                  <select
                    aria-label={`מצב — ${q.label}`}
                    value={a.status}
                    disabled={!write || busy}
                    onChange={(e) => {
                      setDraft({
                        ...draft,
                        answers: {
                          ...draft.answers,
                          [q.id]: {
                            ...a,
                            status: e.target.value as typeof a.status,
                          },
                        },
                      });
                      setSuccess("");
                    }}
                  >
                    {Object.entries(statuses).map(([v, l]) => (
                      <option key={v} value={v}>
                        {l}
                      </option>
                    ))}
                  </select>
                  {proposals
                    .filter((p) => p.question_id === q.id)
                    .map((p) => (
                      <ProposalRow
                        key={p.question_id}
                        proposal={p}
                        current={a.answer}
                        disabled={!write || busy}
                        apply={(t) => apply(p, t)}
                      />
                    ))}
                </div>
              );
            })}
          {open &&
            !questions.some((q) =>
              ["unanswered", "follow_up"].includes(
                answerAt(draft, q.id).status,
              ),
            ) && <p>אין נושאים פתוחים</p>}
          {proposals.some(
            (p) =>
              !questions.some(
                (q) =>
                  q.id === p.question_id &&
                  (open
                    ? ["unanswered", "follow_up"].includes(
                        answerAt(draft, q.id).status,
                      )
                    : q.section === section),
              ),
          ) && (
            <p className="muted">
              יש הצעות גם בנושאים נוספים. עברו ביניהם כדי לעיין.
            </p>
          )}
        </>
      )}
    </section>
  );
}
function ProposalRow({
  proposal: p,
  current,
  disabled,
  apply,
}: {
  proposal: Proposal;
  current: string;
  disabled: boolean;
  apply: (text: string) => void;
}) {
  const [edit, setEdit] = useState(false),
    [text, setText] = useState(p.text);
  return (
    <aside className="intake-proposal">
      <strong>
        {p.kind === "conflict" ? "הצעה לבדיקה — קיימת סתירה" : "הצעה מהסיכום"}
      </strong>
      {p.kind !== "fill" && (
        <div className="intake-compare">
          <div>
            <small>התשובה הקיימת</small>
            <p>{current || "ללא תשובה"}</p>
          </div>
          <div>
            <small>הטקסט המוצע</small>
            <p>{p.text}</p>
          </div>
        </div>
      )}
      {p.kind === "fill" && <p>{p.text}</p>}
      <details>
        <summary>על סמך מה?</summary>
        <p>{p.excerpt}</p>
      </details>
      {p.kind === "conflict" ? (
        <p className="muted">יש לעיין ולערוך את התשובה ידנית.</p>
      ) : (
        <>
          {edit && (
            <textarea
              aria-label="עריכת ההצעה לפני הוספה"
              value={text}
              onChange={(e) => setText(e.target.value)}
              maxLength={1500}
            />
          )}
          <div className="intake-actions">
            <button
              type="button"
              disabled={disabled}
              onClick={() => apply(text)}
            >
              {p.kind === "append" ? "הוספה לתשובה" : "מילוי התשובה"}
            </button>
            <button
              type="button"
              className="secondary"
              onClick={() => setEdit(!edit)}
            >
              עריכה לפני הוספה
            </button>
          </div>
        </>
      )}
    </aside>
  );
}

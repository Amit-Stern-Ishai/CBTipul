import { useEffect, useRef, useState } from "react";
import { useAuth } from "../auth/Auth";
import { useWrite } from "../ui/hooks";
import {
  questions,
  unansweredQuestions,
  statuses,
  answerAt,
  emptyIntake,
  intakeRequest,
  suggestIntake,
  applyProposal,
  intakeMessage,
  intakeEmptySummaryHint,
  type IntakeDocument,
  type IntakeRecord,
  type Proposal,
} from "../data/intake";
import "./intake.css";
export function IntakeEditor({
  patient,
  hasSavedSummaries,
  onDirty,

}: {
  patient: string;
  hasSavedSummaries?: boolean;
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
  const [operation, setOperation] = useState<"load" | "save" | "suggest">("load");
  const [review, setReview] = useState(false);
  const [reviewIds, setReviewIds] = useState<string[]>([]);
  const suggesting = useRef(false);
  const generation = useRef(0),
    identity = useRef("");
  identity.current = `${owner}|${patient}`;
  const dirty =
    loaded &&
    JSON.stringify(draft) !== JSON.stringify(record?.document ?? emptyIntake());
  useEffect(() => onDirty(dirty), [dirty, onDirty]);
  useEffect(() => {
    generation.current++;
    setBusy(false);
    suggesting.current = false;
    setProposals([]);
    setAiDone(false); setReview(false); setReviewIds([]);
    return () => {
      generation.current++;
    };
  }, [owner, patient]);
  async function run(action: "load" | "save") {
    setOperation(action);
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
      setAiDone(false); setReview(false); setReviewIds([]);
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
  }, [owner, patient]);
  async function suggest() {
    if (busy || suggesting.current) return;
    if (hasSavedSummaries === false) { setSuccess(intakeEmptySummaryHint); return; }
    if (!loaded) return;
    suggesting.current = true; setOperation("suggest");
    setSuccess("");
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
        d,
        () => g === generation.current && key === identity.current,
      );
      if (g === generation.current && key === identity.current) {
        setSnapshot(d);
        setProposals(p);
        setAiDone(true); setReview(p.length > 0); setOpen(false); setReviewIds(p.map(x => x.question_id));
      }
    } catch (e) {
      if (g === generation.current) setError(intakeMessage(e));
    } finally {
      if (g === generation.current) { setBusy(false); suggesting.current = false; }
    }
  }
  function apply(p: Proposal, text: string) {
    try {
      setDraft(applyProposal(draft, snapshot!, p, text));
      setProposals(proposals.filter((x) => x !== p));
      setSuccess("ההצעה נוספה לתשובה. יש לשמור את האינטייק.");
    } catch (e) {
      setError(intakeMessage(e));
    }
  }
  return (
    <section className="intake" aria-label="שאלות אינטייק">
      <div className="intake-toolbar">
        <div>
          <p className="muted">{dirty ? "שינויים שלא נשמרו" : record?.revision ? "האינטייק מעודכן" : "אפשר לשמור גם חלק מהתשובות"}</p>
        </div>
        <button
          type="button"
          disabled={!write || busy || !loaded || conflict}
          onClick={() => void run("save")}
        >
          {busy && operation === "save" ? "שומר…" : "שמירת אינטייק"}
        </button>
      </div>
      {error && (
        <div role="alert" className="error">
          <p>{error}</p>
          <button
            type="button"
            disabled={busy}
            onClick={() => {
              if (conflict) {
                if (!dirty || confirm("לטעון את הגרסה השמורה במקום השינויים כאן?")) void run("load");
              } else if (operation === "suggest") void suggest();
              else void run(operation);
            }}
          >
            {conflict ? "טעינת הגרסה העדכנית" : "ניסיון נוסף"}
          </button>
        </div>
      )}
      {success && <p role="status">{success}</p>}
      <button type="button" className="secondary intake-suggest"
        data-unavailable={hasSavedSummaries === false || undefined}
        title={hasSavedSummaries === false ? intakeEmptySummaryHint : undefined}
        disabled={busy || !write} onClick={() => void suggest()}>
        {busy && operation === "suggest" ? "מחפש הצעות בסיכומי המפגשים…" : "הציעו תשובות מסיכומי המפגשים"}
      </button>
      {busy && <p role="status" className="muted">{operation === "suggest" ? "אפשר יהיה לבדוק כל הצעה לפני הוספתה." : operation === "load" ? "טוען את האינטייק…" : "שומר…"}</p>}
      {loaded && (
        <>
          <nav className="intake-sections" aria-label="תצוגת האינטייק">
            <button type="button" aria-pressed={!open && !review} onClick={() => {setOpen(false);setReview(false)}}>לפי נושא</button>
            <button type="button" aria-pressed={open} onClick={() => {setOpen(true);setReview(false)}}>נושאים פתוחים</button>
            {aiDone && reviewIds.length > 0 && <button type="button" aria-pressed={review} onClick={() => {setReview(true);setOpen(false)}}>הצעות ({proposals.length})</button>}
          </nav>
          {!open && !review && <label className="intake-topic">נושא
            <select aria-label="נושא" value={section} onChange={e => setSection(e.target.value)}>
              {[...new Set(questions.map(q => q.section))].map(s => {
                const count = proposals.filter(p => questions.some(q => q.id === p.question_id && q.section === s)).length;
                return <option key={s} value={s}>{s}{count ? ` · ${count} הצעות לבדיקה` : ""}</option>;
              })}
            </select>
          </label>}
          {aiDone && proposals.length === 0 && (
            <p role="status">אין הצעות נוספות לבדיקה</p>
          )}
          {review && proposals.length > 0 && !success && <p className="muted">בדקו והוסיפו לתשובות. לאחר הבדיקה, לחצו על שמירת אינטייק.</p>}
          {questions
            .filter((q) =>
              review ? reviewIds.includes(q.id) : open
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
                        skip={() => setProposals(proposals.filter(x => x !== p))}
                        disabled={!write || busy}
                        apply={(t) => apply(p, t)}
                      />
                    ))}
                </div>
              );
            })}
          <section className="intake-unanswered" aria-label="שאלות שטרם נענו">
            <h3>שאלות שטרם נענו</h3>
            {unansweredQuestions(draft).length === 0 ? <p>כל השאלות הרלוונטיות נענו.</p> :
              <ul>{unansweredQuestions(draft).map(q => <li key={q.id}><button type="button" className="secondary" onClick={() => {
                setOpen(false);setReview(false);setSection(q.section);
                requestAnimationFrame(() => { const field=document.getElementById(`intake-${q.id}`); field?.focus(); field?.scrollIntoView({block:"center"}); });
              }}>{q.label}</button></li>)}</ul>}
          </section>
          {open &&
            !questions.some((q) =>
              ["unanswered", "follow_up"].includes(
                answerAt(draft, q.id).status,
              ),
            ) && <p>אין נושאים פתוחים</p>}

        </>
      )}
    </section>
  );
}
function ProposalRow({
  proposal: p,
  skip,
  disabled,
  apply,
}: {
  proposal: Proposal;
  skip: () => void;
  disabled: boolean;
  apply: (text: string) => void;
}) {
  const [edit, setEdit] = useState(false),
    [text, setText] = useState(p.text);
  return (
    <aside className="intake-proposal">
      {p.kind === "conflict" && <strong>נדרשת בדיקה — קיימת סתירה</strong>}
      <small>{p.kind === "append" ? "תוספת מוצעת לתשובה" : p.kind === "conflict" ? "השוו לתשובה שלכם למעלה" : "תשובה מוצעת"}</small>
      <p>{p.text}</p>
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
              disabled={disabled || !text.trim()}
              onClick={() => apply(text)}
            >
              {p.kind === "append" ? "הוספה לתשובה" : "מילוי התשובה"}
            </button>
            {!edit && <button type="button" className="secondary" disabled={disabled} onClick={() => setEdit(true)}>עריכה לפני הוספה</button>}
          </div>
        </>
      )}
      <button type="button" className="secondary" disabled={disabled} onClick={skip}>דילוג על ההצעה</button>
    </aside>
  );
}

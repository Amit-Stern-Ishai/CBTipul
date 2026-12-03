import {
  useEffect,
  useId,
  useRef,
  useState,
  type ReactNode,
  type CSSProperties,
  type TextareaHTMLAttributes,
} from "react";
import { Plus, Trash2, X, CalendarDays, MessageCircle, Heart, Activity, ScanSearch, Lightbulb, RefreshCw } from "lucide-react";
import mobile from "../mobile-he.json";
import { he } from "../he";
import { ww } from "./he";
import { thinkingErrors, updateItem, type Worksheet } from "./model";
import { DiaryFlow } from "./DiaryFlow";
import vocabulary from "./feeling-vocabulary.json";

type Row = Record<string, unknown>;
const rows = (value: unknown) => (Array.isArray(value) ? (value as Row[]) : []);

/** Grow with content and width changes, without changing the controlled clinical value. */
function GrowingText(props: TextareaHTMLAttributes<HTMLTextAreaElement>) {
  const ref = useRef<HTMLTextAreaElement>(null);
  useEffect(() => {
    const area = ref.current;
    if (!area) return;
    let width = 0;
    const grow = () => {
      area.style.height = "auto";
      area.style.height = `${area.scrollHeight + 2}px`;
    };
    grow();
    let frame = 0;
    const observer = new ResizeObserver(() => {
      if (area.clientWidth !== width) {
        width = area.clientWidth;
        cancelAnimationFrame(frame);
        frame = requestAnimationFrame(grow);
      }
    });
    observer.observe(area);
    return () => { observer.disconnect(); cancelAnimationFrame(frame); };
  }, [props.value]);
  return <textarea {...props} ref={ref} rows={props.rows ?? 3} maxLength={50000} />;
}
const sectionIcons = { event: CalendarDays, thought: MessageCircle, feeling: Heart, behaviour: Activity, examine: ScanSearch, alternative: Lightbulb, review: RefreshCw };
function Section({ title, hint, kind = "event", children }: { title: string; hint?: string; kind?: keyof typeof sectionIcons; children: ReactNode }) {
  const Icon = sectionIcons[kind];
  return (
    <section className="ww-sheet ww-diary-section" data-part={kind} aria-label={title}>
      <div className="ww-diary-heading"><Icon size={19} strokeWidth={1.8} aria-hidden="true" /><h2>{title}</h2>{hint && <details className="ww-diary-hint"><summary aria-label={`הנחיה: ${title}`}>?</summary><p>{hint}</p></details>}</div>
      {children}
    </section>
  );
}
export function Rating({
  title,
  label,
  defaultValue = 50,
  value,
  disabled,
  onChange,
}: {
  title: string;
  label?: string;
  defaultValue?: number;
  value: unknown;
  disabled: boolean;
  onChange: (value: number | null) => void;
}) {
  const id = useId();
  const current = typeof value === "number" ? value : null;
  return (
    <div className="ww-rating">
      <div className="ww-rating-label">
        <label htmlFor={id}>{label ?? title}</label>
        <input
          id={id}
          aria-label={`${title} — אחוז`}
          type="number"
          min={0}
          max={100}
          step={1}
          disabled={disabled}
          value={current ?? ""}
          placeholder="—"
          onChange={(e) =>
            onChange(e.target.value === "" ? null : Math.max(0, Math.min(100, Number(e.target.value))))
          }
        />
        <span aria-hidden="true">%</span>
      </div>
      <div className="ww-rating-track" data-empty={current===null} style={{"--rating-fill":`${current??0}%`} as CSSProperties}>
        <input aria-label={`${title} — מחוון`} aria-valuetext={current===null?'טרם נבחרה עוצמה':`${current}%`} type="range" dir="rtl" min={0} max={100} step={1} value={current??defaultValue} disabled={disabled} onChange={e=>onChange(Number(e.target.value))} onPointerUp={e=>{if(current===null)onChange(Number(e.currentTarget.value));}}/>
        <div className="ww-rating-scale" aria-hidden="true" dir="rtl"><span>0%</span>{current===null&&<span>בחירת עוצמה</span>}<span>100%</span></div>
      </div>
    </div>
  );
}
export function FeelingPicker({
  values,
  third,
  disabled,
  onChange,
}: {
  values: Row[];
  third: boolean;
  disabled: boolean;
  onChange: (rows: Row[]) => void;
}) {
  const id = useId();
  const picker = useRef<HTMLDivElement>(null);
  const search = useRef<HTMLInputElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const [query, setQuery] = useState("");
  const [custom, setCustom] = useState("");
  const [customOpen, setCustomOpen] = useState(false);
  const [error, setError] = useState("");
  const selected = new Set(values.map((row) => String(row.name ?? "").trim()));
  const close = () => {
    picker.current?.hidePopover();
    trigger.current?.focus();
  };
  useEffect(() => {
    if (disabled) picker.current?.hidePopover();
  }, [disabled]);
  const pick = (name: string) => {
    if (disabled || values.length >= 100) return;
    const trimmed = name.trim();
    if (!trimmed) {
      setError("יש להזין שם לרגש.");
      return;
    }
    if (selected.has(trimmed)) {
      setError("הרגש הזה כבר נבחר.");
      return;
    }
    // Mobile picker metadata never enters the response payload. Replace legacy blank placeholders only on explicit selection.
    const next = values.filter((row) => String(row.name ?? "").trim());
    onChange([
      ...next,
      third
        ? { name: trimmed, intensityBefore: null, intensityAfter: null }
        : { name: trimmed, intensity: 80 },
    ]);
    setError("");
    setCustom("");
    setCustomOpen(false);
    search.current?.focus();
  };
  const needle = query.trim();
  return (
    <>
      <button
        ref={trigger}
        type="button"
        className="secondary ww-feeling-add"
        disabled={disabled || values.length >= 100}
        popoverTarget={id}
      >
        <Plus size={16} />
        הוספת רגש
      </button>
      <div
        id={id}
        ref={picker}
        popover="auto"
        className="ww-feeling-picker"
        dir="rtl"
        onToggle={(e) => {
          if (e.newState === "open") {
            setQuery("");
            setError("");
            setCustomOpen(false);
            search.current?.focus();
          }
        }}
      >
        <div className="ww-picker-head">
          <h2>בחירת רגש</h2>
          <button
            type="button"
            className="ww-text-button"
            aria-label="סיום בחירת רגשות"
            onClick={close}
          >
            סיום
          </button>
        </div>
        <p className="ww-quiet">
          אפשר לבחור כמה רגשות. בסיום לחצו על סיום.
        </p>
        <p className="ww-quiet" role="status">נבחרו {selected.size} רגשות</p>
        <label htmlFor={`${id}-search`}>חיפוש רגש</label>
        <input
          ref={search}
          id={`${id}-search`}
          value={query}
          maxLength={100}
          disabled={disabled}
          onChange={(e) => setQuery(e.target.value)}
        />
        <div className="ww-feeling-groups">
          {vocabulary.map((group) => {
            const available = group.feelings.filter(
              (name) =>
                !selected.has(name) && (!needle || name.includes(needle)),
            );
            return (
              available.length > 0 && (
                <section key={group.title}>
                  <h3>{group.title}</h3>
                  <div className="ww-feeling-chips">
                    {available.map((name) => (
                      <button
                        type="button"
                        className="secondary"
                        key={name}
                        disabled={disabled}
                        onClick={() => pick(name)}
                      >
                        {name}
                      </button>
                    ))}
                  </div>
                </section>
              )
            );
          })}
        </div>
        {needle &&
          !vocabulary.some((g) =>
            g.feelings.some((n) => n.includes(needle) && !selected.has(n)),
          ) && <p role="status">לא נמצאו רגשות מתאימים</p>}
        <button
          type="button"
          className="ww-text-button"
          disabled={disabled}
          onClick={() => {
            setCustom(query.trim());
            setCustomOpen(true);
            setError("");
          }}
        >
          <Plus size={16} />
          רגש אחר
        </button>
        {customOpen && (
          <div className="ww-custom-feeling">
            <label htmlFor={`${id}-custom`}>שם הרגש</label>
            <input
              id={`${id}-custom`}
              autoFocus
              maxLength={50000}
              value={custom}
              disabled={disabled}
              onChange={(e) => {
                setCustom(e.target.value);
                setError("");
              }}
              onKeyDown={(e) => {
                if (e.key === "Enter") {
                  e.preventDefault();
                  pick(custom);
                }
              }}
            />
            <button
              type="button"
              disabled={disabled || !custom.trim()}
              onClick={() => pick(custom)}
            >
              הוספה
            </button>
            {error && (
              <p role="alert" className="ww-tone-error">
                {error}
              </p>
            )}
          </div>
        )}
      </div>
    </>
  );
}

export function ThinkingErrorPicker({
  value,
  disabled,
  onChange,
}: {
  value: unknown;
  disabled: boolean;
  onChange: (value: string[] | null) => void;
}) {
  const id = useId();
  const panel = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const [query, setQuery] = useState("");
  const selected = Array.isArray(value) ? (value as string[]) : [];
  const close = () => {
    panel.current?.hidePopover();
    trigger.current?.focus();
  };
  useEffect(() => {
    if (disabled) panel.current?.hidePopover();
  }, [disabled]);
  return (
    <>
      <div className="ww-thinking-selected">
        {thinkingErrors
          .filter(([code]) => selected.includes(code))
          .map(([code, key]) => (
            <button
              type="button"
              className="secondary"
              key={code}
              disabled={disabled}
              aria-label={`הסרת ${String((mobile as Record<string, unknown>)[key])}`}
              onClick={() => {
                const next = selected.filter((v) => v !== code);
                onChange(next.length ? next : null);
              }}
            >
              <span>{String((mobile as Record<string, unknown>)[key])}</span>
              <X size={16} />
            </button>
          ))}
      </div>
      <button
        ref={trigger}
        type="button"
        className="secondary"
        popoverTarget={id}
        disabled={disabled}
      >
        {selected.length ? ww.addThinkingError : "בחירת טעויות חשיבה"}
      </button>
      <div
        id={id}
        ref={panel}
        popover="auto"
        className="ww-feeling-picker ww-thinking-picker"
        dir="rtl"
      >
        <div className="ww-picker-head">
          <h2>בחירת טעויות חשיבה</h2>
          <button
            type="button"
            className="ww-text-button"
            aria-label="סגירת בחירת טעויות חשיבה"
            onClick={close}
          >
            <X size={20} />
          </button>
        </div>
        <label htmlFor={`${id}-search`}>חיפוש טעות חשיבה</label><input id={`${id}-search`} value={query} onChange={e => setQuery(e.target.value)} />
        <div className="ww-thinking-catalogue">
          {thinkingErrors.filter(([code, key]) => !selected.includes(code) && String((mobile as Record<string, unknown>)[key]).includes(query.trim())).map(([code, key]) => (
            <button key={code} type="button" className="secondary" disabled={disabled}
              onClick={() => { onChange([...selected, code]); setQuery(""); close(); }}>
              <Plus size={16} aria-hidden="true" />
              <span>{String((mobile as Record<string, unknown>)[key])}</span>
            </button>
          ))}
          {selected.length === thinkingErrors.length && <p>{ww.allThinkingErrorsSelected}</p>}
        </div>
        <button type="button" onClick={close}>
          סיום הבחירה
        </button>
      </div>
      <div className="ww-errors">
        <label className="ww-none">
          <input
            type="checkbox"
            checked={Array.isArray(value) && value.length === 0}
            disabled={disabled}
            onChange={(e) => onChange(e.target.checked ? [] : null)}
          />
          {ww.thinkingNone}
        </label>
      </div>
      {value === null && <p className="ww-quiet">{ww.thinkingUnaddressed}</p>}
    </>
  );
}

export function DiaryWorksheet({
  item,
  onChange,
  disabled,
  presentation = false,
}: {
  presentation?: boolean;
  item: Worksheet;
  onChange: (next: Worksheet) => void;
  disabled: boolean;
}) {
  const d = item.data,
    third = item.type === "diary_three";
  const set = (key: string, value: unknown) =>
    onChange(updateItem(item, { data: { [key]: value } }));
  const feelings = rows(d.feelings),
    thoughts = rows(d.automatic_thoughts);
  const patch = (key: string, index: number, field: string, value: unknown) =>
    set(
      key,
      rows(d[key]).map((row, i) =>
        i === index ? { ...row, [field]: value } : row,
      ),
    );
  const automaticThoughtReference = (
    <aside className="ww-thought-reference" aria-label="המחשבות האוטומטיות">
          <strong>המחשבות האוטומטיות</strong>
          <ul>{(Array.isArray(d.automatic_thoughts) ? d.automatic_thoughts : []).map((value, index) => {
            const text = third ? String((value as Row).text ?? "") : String(value);
            return text.trim() ? <li key={index}>{text}</li> : null;
          })}</ul>
        </aside>
  );
  const textList = (
    key: string,
    title: string,
    object: boolean,
    rating?: string,
  ) => {
    const values = Array.isArray(d[key]) ? (d[key] as unknown[]) : [];
    return (
      <Section title={title} kind={key === "automatic_thoughts" ? "thought" : "alternative"} hint={third ? (key === "automatic_thoughts" ? ww.thoughtBeforeHelp : ww.alternativeBeliefHelp) : undefined}>
        {key === "alternative_thoughts" && automaticThoughtReference}
        <div className="ww-rows">
          {values.map((value, index) => (
            <div className="ww-diary-row ww-thought-row" key={index}>
              <div className="ww-diary-row-head">
                <label className="ww-visually-hidden" htmlFor={`${item.id}-${key}-${index}`}>
                  {title} {index + 1}
                </label>
                <button
                  type="button"
                  className="ww-text-button ww-danger-text"
                  aria-label={`${ww.removeRow} ${title} ${index + 1}`}
                  disabled={disabled || values.length <= 1}
                  onClick={() =>
                    set(
                      key,
                      values.filter((_, i) => i !== index),
                    )
                  }
                >
                  <Trash2 size={16} />
                </button>
              </div>
              <GrowingText
                rows={1}
                placeholder={key === "automatic_thoughts" ? ww.automaticThoughtPlaceholder : ww.alternativeThoughtPlaceholder}
                id={`${item.id}-${key}-${index}`}
                disabled={disabled}
                value={
                  object ? String((value as Row).text ?? "") : String(value)
                }
                onChange={(e) =>
                  object
                    ? patch(key, index, "text", e.target.value)
                    : set(
                        key,
                        values.map((v, i) =>
                          i === index ? e.target.value : v,
                        ),
                      )
                }
              />
              {rating && (
                <Rating
                  title={
                    rating === "beliefBefore" ? "אמונה לפני" : "אחוז אמונה"
                  }
                  value={(value as Row)[rating]}
                  disabled={disabled}
                  onChange={(v) => patch(key, index, rating, v)}
                />
              )}
            </div>
          ))}
        </div>
        <button
          type="button"
          className="secondary"
          disabled={disabled || values.length >= 100}
          onClick={() => {
            set(key, [
              ...values,
              object
                ? key === "automatic_thoughts"
                  ? { text: "", beliefBefore: null, beliefAfter: null }
                  : { text: "", belief: null }
                : "",
            ]);
            requestAnimationFrame(() => {
              document.getElementById(`${item.id}-${key}-${values.length}`)?.focus();
            });
          }}
        >
          <Plus size={16} />
          {key === "automatic_thoughts" ? ww.addAutomaticThought : ww.addAlternativeThought}
        </button>
      </Section>
    );
  };
  return (
    <DiaryFlow presentation={presentation} key={item.type}>
      {third && <div id={`${item.id}-stage-0`} className="ww-diary-stage" tabIndex={-1}><h2>{ww.diaryThreeBefore}</h2><details><summary>הנחיה</summary><p>{ww.diaryThreeBeforeHelp}</p></details></div>}
      <Section title={third ? ww.situation : ww.event} hint={third ? ww.diaryThreeBeforeHelp : undefined}>
        <label className="ww-sr" htmlFor={`${item.id}-event`}>
          {third ? ww.situation : ww.event}
        </label>
        <GrowingText
          id={`${item.id}-event`}
          disabled={disabled}
          value={String(d[third ? "situation" : "event"] ?? "")}
          onChange={(e) => set(third ? "situation" : "event", e.target.value)}
        />
      </Section>
      {textList(
        "automatic_thoughts",
        he.Diaries016,
        third,
        third ? "beliefBefore" : undefined,
      )}
      <Section kind="feeling" title={third ? "רגשות ועוצמה לפני" : he.Diaries017} hint={third ? ww.feelingBeforeHelp : undefined}>
        <div className="ww-rows">
          {feelings.map((row, index) =>
            String(row.name ?? "").trim() ? (
              <div className="ww-diary-row" key={index}>
                <div className="ww-diary-row-head">
                  <strong>{String(row.name)}</strong>
                  <button
                    type="button"
                    className="ww-text-button ww-danger-text"
                    aria-label={`הסרת רגש ${row.name}`}
                    disabled={disabled}
                    onClick={() =>
                      set(
                        "feelings",
                        feelings.filter((_, i) => i !== index),
                      )
                    }
                  >
                    <Trash2 size={16} />
                  </button>
                </div>
                <Rating
                  label={third ? "עוצמה לפני" : ww.intensity}
                  title={`${third ? "עוצמה לפני" : ww.intensity} — ${row.name}`}
                  value={row[third ? "intensityBefore" : "intensity"]}
                  disabled={disabled}
                  onChange={(v) =>
                    patch(
                      "feelings",
                      index,
                      third ? "intensityBefore" : "intensity",
                      v,
                    )
                  }
                />
              </div>
            ) : null,
          )}
        </div>
        <FeelingPicker
          values={feelings}
          third={third}
          disabled={disabled}
          onChange={(v) => set("feelings", v)}
        />
      </Section>
      {item.type === "diary_one" ? (
        <Section kind="behaviour" title={ww.behaviour}>
          <label className="ww-sr" htmlFor={`${item.id}-behaviour`}>
            {ww.behaviour}
          </label>
          <GrowingText
            id={`${item.id}-behaviour`}
            disabled={disabled}
            value={String(d.behaviour ?? "")}
            onChange={(e) => set("behaviour", e.target.value)}
          />
          <label htmlFor={`${item.id}-symptoms`}>{ww.symptoms}</label>
          <GrowingText
            id={`${item.id}-symptoms`}
            disabled={disabled}
            value={String(d.physical_symptoms ?? "")}
            onChange={(e) => set("physical_symptoms", e.target.value)}
          />
        </Section>
      ) : (
        <>
          {third && <div id={`${item.id}-stage-1`} className="ww-diary-stage" tabIndex={-1}><h2>{ww.diaryThreeExamine}</h2><details><summary>הנחיה</summary><p>{ww.diaryThreeExamineHelp}</p></details></div>}
          <Section kind="examine" title={he.Diaries020} hint={third ? ww.diaryThreeExamineHelp : undefined}>
            {automaticThoughtReference}
            <ThinkingErrorPicker
              value={d.thinking_errors}
              disabled={disabled}
              onChange={(v) => set("thinking_errors", v)}
            />
          </Section>
          {textList(
            "alternative_thoughts",
            he.Diaries021,
            third,
            third ? "belief" : undefined,
          )}
        </>
      )}
      {third && (
        <>
          <div id={`${item.id}-stage-2`} className="ww-diary-stage" tabIndex={-1}><h2>{ww.diaryThreeAfter}</h2><details><summary>הנחיה</summary><p>{ww.diaryThreeAfterHelp}</p></details></div>
          <Section kind="review" title="הערכה מחדש של המחשבות האוטומטיות" hint={ww.thoughtAfterHelp}>
            {thoughts.map((row, index) => (
              <div className="ww-diary-row" key={index}>
                <p className="ww-original-text">{String(row.text ?? "").trim() ? String(row.text) : ww.thoughtMissing}</p>
                <p className="ww-quiet">
                  אמונה לפני:{" "}
                  <b dir="ltr">
                    {row.beliefBefore == null ? "—" : `${row.beliefBefore}%`}
                  </b>
                </p>
                <Rating
                  label="אמונה אחרי"
                  title={`אמונה אחרי — ${index + 1}`}
                  value={row.beliefAfter}
                  disabled={disabled}
                  onChange={(v) =>
                    patch("automatic_thoughts", index, "beliefAfter", v)
                  }
                />
              </div>
            ))}
          </Section>
          <Section kind="feeling" title="רגשות ועוצמה אחרי" hint={ww.feelingAfterHelp}>
            {!feelings.some(row => String(row.name ?? "").trim()) && <p className="ww-quiet">{ww.feelingsMissing}</p>}
            {feelings
              .filter((row) => String(row.name ?? "").trim())
              .map((row) => {
                const index = feelings.indexOf(row);
                return (
                  <div className="ww-diary-row" key={index}>
                    <strong>{String(row.name)}</strong>
                    <p className="ww-quiet">
                      עוצמה לפני:{" "}
                      <b dir="ltr">
                        {row.intensityBefore == null
                          ? "—"
                          : `${row.intensityBefore}%`}
                      </b>
                    </p>
                    <Rating
                      label="עוצמה אחרי"
                      title={`עוצמה אחרי — ${row.name}`}
                      value={row.intensityAfter}
                      disabled={disabled}
                      onChange={(v) =>
                        patch("feelings", index, "intensityAfter", v)
                      }
                    />
                  </div>
                );
              })}
          </Section>
        </>
      )}
    </DiaryFlow>
  );
}

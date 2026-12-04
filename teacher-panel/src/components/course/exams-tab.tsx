"use client";

import { useState, type FormEvent } from "react";
import useSWR from "swr";

import { Button } from "@/components/ui/button";
import { api, fetcher } from "@/lib/api";
import { t } from "@/lib/i18n";

type Kind = keyof typeof t.exams.kinds;
type Timing = keyof typeof t.exams.timing;
type Option = { id?: string; text: string; is_correct: boolean };
type Question = { id?: string; kind: Kind; prompt: string; points: number; options: Option[] };
type Exam = {
  id: string; title: string; description: string; opens_at: string; closes_at: string;
  duration_minutes: number; max_attempts: number; pass_score_percent: number;
  shuffle_questions: boolean; shuffle_options: boolean; show_results: Timing;
  locked: boolean; questions: Question[]; proctoring_enabled: boolean;
};
type ProctorType = keyof typeof t.exams.proctorEvents;
type Risk = Partial<Record<ProctorType, { count: number; duration_ms: number }>>;
type Event = { id: string; event_type: ProctorType; started_at: string; duration_ms: number; details: Record<string, number> };
type Attempt = { id: string; number: number; student_name: string; status: keyof typeof t.exams.status; score: number | null; risk: Risk };
type Answer = { question_id: string; kind: Kind; prompt: string; text: string | null; max_points: number; points: number | null };

const fieldClass = "w-full rounded-md border bg-background px-3 py-2 text-sm";
const dateField = (iso: string) => {
  const date = new Date(iso);
  return new Date(date.valueOf() - date.getTimezoneOffset() * 60_000).toISOString().slice(0, 16);
};

function ExamForm({ exam, submit, close }: { exam?: Exam; submit: (body: unknown) => void; close: () => void }) {
  function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const number = (name: string) => data.get(name) ? Number(data.get(name)) : null;
    submit({
      title: data.get("title"), description: data.get("description"),
      opens_at: new Date(String(data.get("opens_at"))).toISOString(),
      closes_at: new Date(String(data.get("closes_at"))).toISOString(),
      ...(exam?.locked ? {} : {
        duration_minutes: number("duration_minutes"), max_attempts: number("max_attempts"),
        pass_score_percent: number("pass_score_percent"), show_results: data.get("show_results") || null,
        shuffle_questions: data.get("shuffle_questions") === "default" ? null : data.get("shuffle_questions") === "yes",
        shuffle_options: data.get("shuffle_options") === "default" ? null : data.get("shuffle_options") === "yes",
        proctoring_enabled: data.get("proctoring_enabled") === "default" ? null : data.get("proctoring_enabled") === "yes",
      }),
    });
  }
  return (
    <form onSubmit={save} className="grid gap-3 rounded-md border p-4">
      <label>{t.exams.title}<input name="title" className={fieldClass} required maxLength={255} defaultValue={exam?.title} /></label>
      <label>{t.courses.description}<textarea name="description" className={fieldClass} maxLength={4000} defaultValue={exam?.description} /></label>
      <div className="grid gap-2 sm:grid-cols-2">
        <label>{t.exams.opens}<input name="opens_at" className={fieldClass} type="datetime-local" required defaultValue={exam && dateField(exam.opens_at)} /></label>
        <label>{t.exams.closes}<input name="closes_at" className={fieldClass} type="datetime-local" required defaultValue={exam && dateField(exam.closes_at)} /></label>
      </div>
      {!exam?.locked && (
        <div className="grid gap-2 sm:grid-cols-3">
          <label>{t.exams.duration}<input name="duration_minutes" className={fieldClass} type="number" min={1} max={1440} defaultValue={exam?.duration_minutes} /></label>
          <label>{t.exams.maxAttempts}<input name="max_attempts" className={fieldClass} type="number" min={1} max={20} defaultValue={exam?.max_attempts} /></label>
          <label>{t.exams.passScore}<input name="pass_score_percent" className={fieldClass} type="number" min={0} max={100} defaultValue={exam?.pass_score_percent} /></label>
          <label>{t.exams.resultVisibility}<select name="show_results" className={fieldClass} defaultValue={exam?.show_results ?? ""}>
            <option value="">{t.exams.default}</option>
            {Object.entries(t.exams.timing).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
          </select></label>
          {(["shuffle_questions", "shuffle_options", "proctoring_enabled"] as const).map((name) => (
            <label key={name}>{t.exams[name]}<select name={name} className={fieldClass} defaultValue={exam ? (exam[name] ? "yes" : "no") : "default"}>
              <option value="default">{t.exams.default}</option><option value="yes">{t.exams.yes}</option><option value="no">{t.exams.no}</option>
            </select></label>
          ))}
        </div>
      )}
      <div className="flex gap-2"><Button type="submit">{t.app.save}</Button><Button type="button" variant="outline" onClick={close}>{t.app.cancel}</Button></div>
    </form>
  );
}

function QuestionForm({ question, locked, save, close }: {
  question?: Question; locked: boolean; save: (value: Question) => void; close: () => void;
}) {
  const [kind, setKind] = useState<Kind>(question?.kind ?? "short_text");
  const [options, setOptions] = useState<Option[]>(question?.options ?? []);
  const editOption = (index: number, change: Partial<Option>) => setOptions(current =>
    current.map((option, position) => position === index ? { ...option, ...change } : option));
  return (
    <form className="grid gap-2 rounded-md border p-3" onSubmit={(event) => {
      event.preventDefault();
      const data = new FormData(event.currentTarget);
      save({ id: question?.id, kind, prompt: String(data.get("prompt")),
        points: locked ? question!.points : Number(data.get("points")), options: kind === "short_text" ? [] : options });
    }}>
      <label>{t.exams.question}<textarea required name="prompt" className={fieldClass} maxLength={2000} defaultValue={question?.prompt} /></label>
      {!locked && <div className="grid gap-2 sm:grid-cols-2">
        <label>{t.exams.questionType}<select className={fieldClass} value={kind} onChange={(e) => setKind(e.target.value as Kind)}>
          {Object.entries(t.exams.kinds).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
        </select></label>
        <label>{t.exams.points}<input name="points" className={fieldClass} type="number" min={1} max={100} required defaultValue={question?.points ?? 1} /></label>
      </div>}
      {kind !== "short_text" && options.map((option, index) => <div key={option.id ?? index} className="grid gap-2 sm:grid-cols-[1fr_auto_auto] sm:items-end">
        <label>{t.exams.option} {index + 1}<input required maxLength={2000} className={fieldClass} value={option.text}
          onChange={(e) => editOption(index, { text: e.target.value })} /></label>
        <label className="flex gap-2 items-center pb-2"><input type="checkbox" disabled={locked} checked={option.is_correct}
          onChange={(e) => editOption(index, { is_correct: e.target.checked })} />{t.exams.correct}</label>
        {!locked && <Button type="button" size="sm" variant="outline" onClick={() => setOptions(current => current.filter((_, i) => i !== index))}>{t.app.delete}</Button>}
      </div>)}
      {kind !== "short_text" && !locked && options.length < 12 &&
        <Button type="button" variant="outline" onClick={() => setOptions(current => [...current, { text: "", is_correct: false }])}>{t.exams.addOption}</Button>}
      <div className="flex gap-2"><Button type="submit">{t.app.save}</Button><Button type="button" variant="outline" onClick={close}>{t.app.cancel}</Button></div>
    </form>
  );
}

function ExamResults({ base }: { base: string }) {
  const { data, error, mutate } = useSWR<Attempt[]>(base + "/attempts", fetcher);
  const [selected, setSelected] = useState<string>();
  const [gradeError, setGradeError] = useState("");
  const detail = useSWR<{ answers: Answer[]; timeline: Event[] }>(selected ? base + "/attempts/" + selected : null, fetcher);
  async function grade(question: Answer, points: number) {
    try {
      await api(base + "/attempts/" + selected + "/grades/" + question.question_id, { method: "PUT", json: { points } });
      setGradeError("");
      await Promise.all([mutate(), detail.mutate()]);
    } catch (e) { setGradeError(e instanceof Error ? e.message : t.app.genericError); }
  }
  if (error) return <p role="alert">{error.message}</p>;
  if (!data) return <p>{t.app.loading}</p>;
  return (
    <section className="grid gap-3">
      <a className="w-fit underline" href={"/api/bff" + base + "/attempts/export"} download="exam-results.csv">{t.exams.export}</a>
      <div className="overflow-x-auto"><table className="w-full text-left text-sm">
        <thead><tr><th>{t.students.name}</th><th>{t.exams.attempt}</th><th>{t.exams.state}</th><th>{t.exams.score}</th><th>{t.exams.risk}</th></tr></thead>
        <tbody>{data.map(row => <tr className="border-t" key={row.id}>
          <td><Button size="sm" variant="link" onClick={() => setSelected(row.id)}>{row.student_name}</Button></td>
          <td>{row.number}</td><td>{t.exams.status[row.status]}</td><td>{row.score == null ? "–" : row.score + "%"}</td>
          <td>{Object.values(row.risk).length > 0 && <span className="rounded border px-2 py-1" title={t.exams.review}>
            {Object.values(row.risk).reduce((count, item) => count + item.count, 0)} {t.exams.events}
          </span>}</td>
        </tr>)}</tbody>
      </table></div>
      {!data.length && <p>{t.app.empty}</p>}
      {(gradeError || detail.error) && <p role="alert">{gradeError || detail.error?.message}</p>}
      {detail.data && <section className="grid gap-2 rounded-md border p-3">
        <h3 className="font-medium">{t.exams.timeline}</h3>
        {detail.data.timeline.length === 0 && <p>{t.app.empty}</p>}
        <ul>{detail.data.timeline.map(event => <li className="flex flex-wrap gap-2 border-b py-2 text-sm" key={event.id}>
          <time dateTime={event.started_at}>{new Date(event.started_at).toLocaleString("uz-UZ")}</time>
          <span>{t.exams.proctorEvents[event.event_type]}</span>
          <span>{(event.duration_ms / 1000).toFixed(1)} s</span>
          {Object.entries(event.details).map(([key, value]) =>
            <span key={key}>{t.exams.proctorDetails[key as keyof typeof t.exams.proctorDetails]} {value}</span>)}
        </li>)}</ul>
      </section>}
      {detail.data?.answers.filter(answer => answer.kind === "short_text" && answer.text?.trim()).map(answer => (
        <form key={answer.question_id} className="grid gap-2 rounded-md border p-3" onSubmit={e => {
          e.preventDefault(); void grade(answer, Number(new FormData(e.currentTarget).get("points")));
        }}>
          <p className="font-medium">{answer.prompt}</p><p className="whitespace-pre-wrap">{answer.text}</p>
          <label>{t.exams.points} / {answer.max_points}<input name="points" type="number" min={0} max={answer.max_points}
            required defaultValue={answer.points ?? undefined} className={fieldClass} /></label>
          <Button type="submit" className="w-fit">{t.exams.grade}</Button>
        </form>
      ))}
    </section>
  );
}

export function ExamsTab({ courseId }: { courseId: string }) {
  const path = "/teacher/courses/" + courseId + "/exams";
  const { data, error, mutate } = useSWR<Exam[]>(path, fetcher);
  const [activeId, setActiveId] = useState<string>();
  const [examForm, setExamForm] = useState<"create" | "edit">();
  const [questionForm, setQuestionForm] = useState<string>();
  const [notice, setNotice] = useState("");
  const [results, setResults] = useState(false);
  const [busy, setBusy] = useState(false);
  const exam = data?.find(item => item.id === activeId);
  const base = "/teacher/exams/" + activeId;

  async function request(url: string, method: string, json?: unknown) {
    setBusy(true);
    setNotice("");
    try {
      const saved = await api<Exam | undefined>(url, { method, json });
      if (method === "POST" && url === path) setActiveId(saved?.id);
      if (method === "DELETE" && url === base) setActiveId(undefined);
      setExamForm(undefined);
      setQuestionForm(undefined);
      await mutate();
    } catch (e) {
      setNotice(e instanceof Error ? e.message : t.app.genericError);
    } finally { setBusy(false); }
  }

  return (
    <fieldset disabled={busy} className="grid gap-4">
      <Button className="w-fit" onClick={() => setExamForm("create")}>{t.exams.new}</Button>
      {(notice || error) && <p role="alert" className="text-destructive">{notice || error?.message}</p>}
      {examForm && <ExamForm key={examForm} exam={examForm === "edit" ? exam : undefined}
        close={() => setExamForm(undefined)} submit={body => void request(examForm === "create" ? path : base,
          examForm === "create" ? "POST" : "PUT", body)} />}
      {!data ? <p>{t.app.loading}</p> : data.length === 0 ? <p>{t.app.empty}</p> : (
        <ul className="grid gap-2 sm:grid-cols-2">
          {data.map(item => <li key={item.id}><Button variant={item.id === activeId ? "default" : "outline"} onClick={() => {
            setActiveId(item.id); setQuestionForm(undefined); setExamForm(undefined); setResults(false);
          }}>{item.title}</Button></li>)}
        </ul>
      )}
      {exam && <section key={exam.id} className="grid gap-3 rounded-md border p-4">
        <h2 className="font-semibold">{exam.title}</h2>
        {exam.locked && <p className="text-sm text-muted-foreground">{t.exams.locked}</p>}
        <div className="flex flex-wrap gap-2">
          <Button size="sm" variant="outline" onClick={() => setExamForm("edit")}>{t.app.edit}</Button>
          {!exam.locked && <Button size="sm" variant="outline" onClick={() => {
            if (window.confirm(t.exams.deleteConfirm)) void request(base, "DELETE");
          }}>{t.app.delete}</Button>}
          <Button size="sm" variant="outline" onClick={() => setResults(!results)}>{t.exams.results}</Button>
          {!exam.locked && <Button size="sm" onClick={() => setQuestionForm("new")}>{t.exams.addQuestion}</Button>}
        </div>
        {results && <ExamResults base={base} />}
        <ul className="grid gap-2">
          {exam.questions.map(question => <li key={question.id} className="flex flex-wrap items-center gap-2 border-t pt-2">
            <span className="grow">{question.prompt}</span>
            <Button size="sm" variant="outline" onClick={() => setQuestionForm(question.id)}>{t.app.edit}</Button>
            {!exam.locked && <Button size="sm" variant="outline" onClick={() => {
              if (window.confirm(t.exams.deleteConfirm)) void request(base + "/questions/" + question.id, "DELETE");
            }}>{t.app.delete}</Button>}
          </li>)}
        </ul>
        {questionForm && <QuestionForm key={questionForm} question={exam.questions.find(question => question.id === questionForm)}
          locked={exam.locked} close={() => setQuestionForm(undefined)} save={({ id, ...body }) => {
            const url = base + "/questions" + (id ? "/" + id : "");
            if (exam.locked) {
              void request(url, "PATCH", { prompt: body.prompt, option_texts: Object.fromEntries(body.options.map(o => [o.id, o.text])) });
            } else {
              void request(url, id ? "PUT" : "POST", { ...body, options: body.options.map(o => ({ text: o.text, is_correct: o.is_correct })) });
            }
          }} />}
      </section>}
    </fieldset>
  );
}

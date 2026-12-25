// 自己改一个项目的介绍和标签（GitHub这条线第 13 张）：在原处摊开，六样都能改；能做什么、什么时候用得上一行一条。
// 以前自己改过的几样写着「重新生成时保留」，能改成不保留。⌘↩ 保存；Esc 取消，改了没保存的先问一句。
// 保存以后等新的那一份到了再收起来，不闪一下旧的。
import { useEffect, useId, useState, type KeyboardEvent, type ReactNode } from 'react';
import type { IntroPart, ProjectIntro, ProjectIntrosApi, ProjectTagsApi } from '../../bridge';
import { askConfirm, Button, isComposing, TextArea, TextInput } from '../../parts';
import { changeForm, closeForm, editOf, isChanged, PART_NAMES, type IntroForm } from './introForm';
import { TagField } from './TagField';
import './introEditor.css';

/** 存上了，新的那一份最多等这么久 */
const LATE_MS = 600;

const ABANDON = { title: '放弃未保存的修改？', confirmLabel: '放弃修改', cancelLabel: '继续编辑', initial: 'no' } as const;

export function IntroEditor({ id, form, intro, hint, intros, labels }: {
  id: number;
  form: IntroForm;
  intro: ProjectIntro | null;
  /** 一句话空着时的灰字：GitHub 上的原简介 */
  hint: string;
  intros: ProjectIntrosApi;
  /** 标签表 */
  labels: ProjectTagsApi;
}) {
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState('');
  // 存上那一刻手里的那份；换成别的了，就是新的到了
  const [stale, setStale] = useState<ProjectIntro | null | undefined>(undefined);
  useEffect(() => {
    if (stale === undefined) return;
    if (stale !== intro) return closeForm(id);
    const timer = setTimeout(() => closeForm(id), LATE_MS);
    return () => clearTimeout(timer);
  }, [stale, intro, id]);
  const put = (change: Partial<IntroForm>) => {
    setProblem('');
    changeForm(id, () => change);
  };
  const save = async () => {
    if (busy) return;
    if (!isChanged(form, intro)) return closeForm(id);
    if (!form.line.trim()) return setProblem('请填写一句话介绍');
    setBusy(true);
    const result = await intros.edit(id, editOf(form));
    if (result.ok) return setStale(intro);
    setBusy(false);
    setProblem(result.reason === 'offline' ? '无法连接后台，未能保存' : result.message);
  };
  const cancel = async () => {
    if (isChanged(form, intro) && !(await askConfirm(ABANDON))) return;
    closeForm(id);
  };
  const key = (event: KeyboardEvent) => {
    if (event.defaultPrevented || isComposing(event.nativeEvent)) return;
    if (event.key === 'Escape') void cancel();
    else if (event.key === 'Enter' && event.metaKey) void save();
    else return;
    event.preventDefault();
    event.stopPropagation();
  };
  const part = (name: IntroPart, field: (label: string) => ReactNode, note?: string) => (
    <Part name={name} note={note} edited={intro?.edited.includes(name) === true} released={form.release.includes(name)}
      onRelease={(on) => put({ release: on ? [...form.release, name] : form.release.filter((one) => one !== name) })}>
      {field}
    </Part>
  );
  return (
    <form
      className="intro-form"
      aria-label="编辑介绍"
      onKeyDown={key}
      onSubmit={(event) => {
        event.preventDefault();
        void save();
      }}
    >
      {part('line', (label) => (
        <TextInput autoFocus aria-labelledby={label} value={form.line} placeholder={hint} invalid={problem !== '' && !form.line.trim()}
          onChange={(event) => put({ line: event.target.value })} />
      ))}
      {part('about', (label) => (
        <TextArea rows={4} aria-labelledby={label} value={form.about} onChange={(event) => put({ about: event.target.value })} />
      ))}
      <div className="intro-form-pair">
        {part('abilities', (label) => (
          <TextArea rows={4} aria-labelledby={label} value={form.abilities} onChange={(event) => put({ abilities: event.target.value })} />
        ), '每行一条')}
        {part('scenes', (label) => (
          <TextArea rows={4} aria-labelledby={label} value={form.scenes} onChange={(event) => put({ scenes: event.target.value })} />
        ), '每行一条')}
      </div>
      <div className="intro-form-pair">
        {(['tags', 'tech'] as const).map((kind) => (
          <div key={kind}>
            {part(kind, () => (
              <TagField kind={kind} tags={form[kind]} api={labels} onChange={(change) => changeForm(id, (now) => ({ [kind]: change(now[kind]) }))} />
            ))}
          </div>
        ))}
      </div>
      <div className="intro-form-acts">
        <Button type="submit" variant="primary" busy={busy}>
          保存
        </Button>
        <Button variant="plain" onClick={() => void cancel()}>
          取消
        </Button>
        {problem && (
          <p className="intro-form-problem" role="alert">
            {problem}
          </p>
        )}
      </div>
    </form>
  );
}

function Part({ name, note, edited, released, onRelease, children }: {
  name: IntroPart;
  note?: string;
  edited: boolean;
  released: boolean;
  onRelease(on: boolean): void;
  children: (label: string) => ReactNode;
}) {
  const label = useId();
  return (
    <section className="intro-form-part" data-part={name}>
      <header>
        <h2 id={label}>{PART_NAMES[name]}</h2>
        {note && <span>{note}</span>}
        {edited && (
          <span className="intro-form-kept">
            {released ? '重新生成时可替换' : '重新生成时保留'}
            <button type="button" className="part-focus" onClick={() => onRelease(!released)}>
              {released ? '保留' : '不再保留'}
            </button>
          </span>
        )}
      </header>
      {children(label)}
    </section>
  );
}

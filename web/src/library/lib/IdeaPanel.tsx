// 改一条选题写没写过的小面板：未写、已写、已过时一样一行，点哪行就是哪一种。「已写」那一行带着一个框，写好的发在哪可以贴进去，不贴也行。
// 一打开光标就在框里：贴上、↩ 就是「已写」加链接；↑↓ 换着挑一行。贴了字点别处也存，Esc 不改。没存成留在原处，已经关掉的在提示条上能接着改。
// 链接多半要去浏览器里拷贝：换到别的软件再回来，面板还开着（stays）。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { Idea, IdeaState, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { changeKnowledge } from '../../knowledge';
import { kbPage, navGo } from '../../nav';
import { isComposing, openPanel, showToast, TextInput } from '../../parts';
import { doneText, failText, IDEA_STATES } from './ideaWords';
import './idea.css';

interface Target {
  id: string;
  idea: Idea;
}

/** 贴着 at 打开；draft 是上回没存成的那串字 */
export function openIdeaPanel(shell: WindowShell, at: HTMLElement, one: Target, draft?: string): void {
  const save = (state: IdeaState, url: string, left: boolean) => mark(shell, one, state, url, left ? () => reopen(shell, one, url) : undefined);
  openPanel(at, (close) => <IdeaPanel idea={one.idea} draft={draft} onSave={save} close={close} />, { label: '选题状态', stays: true });
}

/** 点别处存的没存成，要接着改：眼前还有它那颗按钮就贴着打开；已经到别的页去了，先回它那一页，按钮一画出来就打开 */
function reopen(shell: WindowShell, one: Target, draft: string): void {
  const at = document.querySelector<HTMLElement>(`[data-idea="${one.id}"]`);
  if (at) return openIdeaPanel(shell, at, one, draft);
  waiting = { id: one.id, draft };
  navGo(kbPage(['entry', one.id]));
}

let waiting: { id: string; draft: string } | null = null;

/** 这一条有没有等着接着改的那串字：拿走就没了 */
export function takeDraft(id: string): string | null {
  if (waiting?.id !== id) return null;
  const { draft } = waiting;
  waiting = null;
  return draft;
}

/** 改成了说一句，能撤销；没改成说为什么 */
async function mark(shell: WindowShell, { id, idea }: Target, state: IdeaState, url: string, again?: () => void): Promise<boolean> {
  const done = await changeKnowledge(shell, { op: 'status', id, state, ...(url ? { url } : {}) });
  if (!done.ok) {
    showToast(failText(idea, state, done.message), { icon: 'alert', actions: again ? [{ label: '接着改', onClick: again }] : [] });
    return false;
  }
  const undo = async () => {
    const back = await changeKnowledge(shell, { op: 'undo', turn: done.value.turn });
    if (!back.ok) showToast(`无法撤销：${back.message}`, { icon: 'alert' });
  };
  showToast(doneText(idea, state, url), { actions: [{ label: '撤销', onClick: () => void undo() }] });
  return true;
}

interface Props {
  idea: Idea;
  draft: string | undefined;
  /** 存成了回 true；left：面板已经关了（点了别处） */
  onSave(state: IdeaState, url: string, left: boolean): Promise<boolean>;
  close(): void;
}

function IdeaPanel({ idea, draft, onSave, close }: Props) {
  const was = idea.url ?? '';
  const [text, setText] = useState(draft ?? was);
  const [at, setAt] = useState<IdeaState>(draft === undefined ? idea.state : 'written');
  const [wrong, setWrong] = useState(false);
  const busy = useRef(false);
  // 已经存了、正在存、或者不要了：关掉的时候不再存一回
  const settled = useRef(false);
  const link = text.trim();
  const typed = link !== was;
  /** 照现在这样会存成哪一种：打了链接就是已写 */
  const going = typed && link ? 'written' : idea.state;
  const latest = useRef({ link, typed, onSave });
  latest.current = { link, typed, onSave };

  const choose = async (state: IdeaState) => {
    if (busy.current) return;
    settled.current = true;
    if (state === idea.state && (state !== 'written' || !typed)) return close();
    busy.current = true;
    const saved = await onSave(state, state === 'written' ? link : '', false);
    busy.current = false;
    if (saved) return close();
    settled.current = false;
    setWrong(state === 'written' && link !== '');
  };

  useEffect(() => {
    // 小面板在 document 上接住 Esc 就关了，这里抢在它前面记下「不要了」
    const key = (event: globalThis.KeyboardEvent) => {
      if (event.key === 'Escape' && !isComposing(event)) settled.current = true;
    };
    window.addEventListener('keydown', key, true);
    return () => {
      window.removeEventListener('keydown', key, true);
      const { link, typed, onSave } = latest.current;
      if (!settled.current && typed) void onSave('written', link, true);
    };
  }, []);

  const press = (event: KeyboardEvent) => {
    if (isComposing(event.nativeEvent)) return;
    const n = IDEA_STATES.findIndex((one) => one.value === at);
    if (event.key === 'ArrowDown') setAt(IDEA_STATES[Math.min(IDEA_STATES.length - 1, n + 1)]!.value);
    else if (event.key === 'ArrowUp') setAt(IDEA_STATES[Math.max(0, n - 1)]!.value);
    else if (event.key === 'Enter') void choose(at);
    else return;
    event.preventDefault();
  };

  return (
    <div className="idea-panel" role="radiogroup" aria-label="选题状态" onKeyDown={press}>
      {IDEA_STATES.map((one) => (
        <div key={one.value} className="idea-choice" data-hi={one.value === at || undefined} onPointerMove={() => setAt(one.value)}>
          <button type="button" role="radio" tabIndex={-1} aria-checked={one.value === going} onClick={() => void choose(one.value)}>
            <span>{one.value === going && <Icon name="check" size="md" />}</span>
            {one.label}
          </button>
          {one.value === 'written' && (
            <TextInput
              value={text}
              aria-label="发布链接"
              placeholder="发布链接（选填）"
              spellCheck={false}
              invalid={wrong}
              onFocus={(event) => event.target.select()}
              onChange={(event) => {
                setText(event.target.value);
                setAt('written');
                setWrong(false);
              }}
            />
          )}
        </div>
      ))}
    </div>
  );
}

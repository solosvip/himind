// 起名、改名的小面板：贴着要改的那一处弹出来，上面一行写着在做什么、原来叫什么，中间一个框，下面取消和保存。一打开就选中原来的名字。
// ↩、点保存、点别处都存；「取消」和 Esc 不改。没存成留在原处，打的字不丢。
import { useEffect, useRef, useState } from 'react';
import { Button } from './Button';
import { isComposing } from './composing';
import { TextInput } from './Field';
import { openPanel } from './float/floatStore';
import './namePanel.css';

export interface NamePanelOptions {
  /** 在做什么：「重命名」「新建分类」 */
  title: string;
  /** 原来的名字：写在标题后面，没变就不存；新起的不写 */
  name?: string;
  /** 打开时框里已经有的字：上回没存成的那份。不写是原来的名字 */
  draft?: string;
  /** 框里是什么（读屏念） */
  label: string;
  placeholder?: string;
  /** 名字最多几个字 */
  longest: number;
  /** 保存那颗写什么 */
  saveLabel?: string;
  align?: 'start' | 'end';
  /** 存成了回 true；left：面板已经关了（点了别处） */
  onSave(name: string, left: boolean): Promise<boolean>;
}

export function openNamePanel(at: HTMLElement, options: NamePanelOptions): void {
  openPanel(at, (close) => <NamePanel {...options} close={close} />, { align: options.align, label: options.title });
}

const nameOf = (typed: string) => typed.replace(/\s+/g, ' ').trim();

function NamePanel({ title, name: was = '', draft, label, placeholder, longest, saveLabel = '保存', onSave, close }: NamePanelOptions & { close(): void }) {
  const [text, setText] = useState(draft ?? was);
  const [busy, setBusy] = useState(false);
  // 已经存了、正在存、或者不要了：关掉的时候不再存一回
  const settled = useRef(false);
  const chosen = useRef(false);
  const latest = useRef({ text, onSave });
  latest.current = { text, onSave };
  const name = nameOf(text);

  const cancel = () => {
    settled.current = true;
    close();
  };
  const save = async () => {
    if (busy || !name) return;
    if (name === was) return cancel();
    setBusy(true);
    settled.current = true;
    const saved = await onSave(name, false);
    setBusy(false);
    if (saved) close();
    else settled.current = false;
  };

  useEffect(() => {
    // 小面板在 document 上接住 Esc 就关了，这里抢在它前面记下「不要了」
    const key = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && !isComposing(event)) settled.current = true;
    };
    window.addEventListener('keydown', key, true);
    return () => {
      window.removeEventListener('keydown', key, true);
      const typed = nameOf(latest.current.text);
      if (!settled.current && typed && typed !== was) void latest.current.onSave(typed, true);
    };
  }, [was]);

  return (
    <div className="name-panel">
      <div className="name-panel-h">
        {title}
        {was && <span>{was}</span>}
      </div>
      <TextInput
        value={text}
        onChange={(event) => setText(event.target.value)}
        aria-label={label}
        placeholder={placeholder}
        maxLength={longest}
        onFocus={(event) => {
          if (chosen.current) return;
          chosen.current = true;
          event.target.select();
        }}
        onKeyDown={(event) => {
          if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
          event.preventDefault();
          void save();
        }}
      />
      <div className="name-panel-foot">
        <Button size="sm" onClick={cancel}>
          取消
        </Button>
        <Button size="sm" variant="primary" busy={busy} disabled={!name} onClick={() => void save()}>
          {saveLabel}
        </Button>
      </div>
    </div>
  );
}

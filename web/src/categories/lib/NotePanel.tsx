// 看和改一个分类的说明（快速决策和技能第 05 张，样子是第 04 张用户选的：右键「分类说明」，贴着那一行弹出来）：
// 收什么、不收什么，AI 自动归类时照着看。直接写在框里，点「完成」、⌘↩、点别处、切去别的应用都存；「取消」和 Esc 不要这回改的。
// 全删空了就是没有说明。没存成留在原处，写的字不丢（点别处关掉时没存成的，提示条说一声）。
import { useEffect, useRef, useState } from 'react';
import { MAX_NOTE, type Category } from '../../bridge';
import { Button, isComposing, TextArea } from '../../parts';
import './notePanel.css';

export interface NotePanelProps {
  category: Category;
  /** 存成了回 true */
  onSave(note: string | null): Promise<boolean>;
}

/** 剩多少字以内才写还能写几个 */
const NEAR = 50;

export function NotePanel({ category, onSave, close }: NotePanelProps & { close(): void }) {
  const was = category.note ?? '';
  const [text, setText] = useState(was);
  const [busy, setBusy] = useState(false);
  // 已经存了、正在存、或者不要了：关掉的时候不再存一回
  const settled = useRef(false);
  const seen = useRef(false);
  const latest = useRef({ text, onSave });
  latest.current = { text, onSave };
  const left = MAX_NOTE - text.length;

  const cancel = () => {
    settled.current = true;
    close();
  };
  const save = async () => {
    const note = text.trim();
    if (note === was) return cancel();
    setBusy(true);
    settled.current = true;
    const saved = await onSave(note || null);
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
      const note = latest.current.text.trim();
      if (!settled.current && note !== was) void latest.current.onSave(note || null);
    };
  }, [was]);

  return (
    <div className="note-panel">
      <div className="note-panel-h">
        分类说明<span>{category.name}</span>
      </div>
      <TextArea
        rows={5}
        maxLength={MAX_NOTE}
        value={text}
        aria-label="分类说明"
        // 打开写过的：光标停在末尾，接着往下写（小面板一摆好就聚焦，浏览器默认停在最前面）
        onFocus={(event) => {
          if (seen.current) return;
          seen.current = true;
          event.target.setSelectionRange(event.target.value.length, event.target.value.length);
        }}
        placeholder={category.source === 'image' ? '收哪些画面，几样之间用顿号隔开' : '收什么，不收什么'}
        onChange={(event) => setText(event.target.value)}
        onKeyDown={(event) => {
          if (event.key !== 'Enter' || !event.metaKey || isComposing(event.nativeEvent)) return;
          event.preventDefault();
          void save();
        }}
      />
      <div className="note-panel-foot">
        <span>{left <= NEAR ? `还可输入 ${left} 字` : 'AI 自动归类时参照'}</span>
        <Button size="sm" onClick={cancel}>
          取消
        </Button>
        <Button size="sm" variant="primary" busy={busy} onClick={() => void save()}>
          完成
        </Button>
      </div>
    </div>
  );
}

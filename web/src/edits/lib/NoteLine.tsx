// 一处改动下面那一行标注：正在写的是一格（回车、点到别处都算写完），写好的是一行蓝底的字、点了再改，照着改好的号换成勾、字变灰。
// 号和交过去的先后一样，聊天里我那句也照这个号列。
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import type { EditRow } from '../../bridge';
import { Icon } from '../../icons';
import { isComposing, Keycap, RowButton } from '../../parts';
import type { EditFeed } from './editFeed';
import { draftsIn, dropNote, keepNote, notes, typed, typeNote, writeNote, type Draft } from './notes';

/** 后台一处最多收这么多字 */
const LONGEST = 500;

export interface NoteLineProps {
  feed: EditFeed;
  /** 同一条改了几样的，一起写一句 */
  rows: readonly EditRow[];
  /** 排在一张单子里的是 li */
  as?: 'li' | 'div';
}

export function NoteLine({ feed, rows, as: Line = 'li' }: NoteLineProps) {
  const ids = rows.map((one) => one.id), mine = ({ row }: { row: number }) => ids.includes(row);
  const draft = useSyncExternalStore(notes.subscribe, () => notes.get().drafts.find(mine));
  const at = useSyncExternalStore(notes.subscribe, () => numberOf(feed.id, draft));
  const writing = useSyncExternalStore(notes.subscribe, () => { const now = notes.get().writing; return now && mine(now) ? now : null; });
  const done = rows.find((one) => one.note !== null);
  if (writing) return <Line className="ed-note" data-writing=""><b>{at}</b><Field key={writing.row} /></Line>;
  if (draft) {
    return (
      <Line className="ed-note" data-content="">
        <b>{at}</b>
        <button type="button" className="ed-note-text part-focus" onClick={() => writeNote({ ...draft, was: done?.note ?? null })}>{draft.text}</button>
        <RowButton size="sm" icon="close" label="删除标注" onClick={() => dropNote(draft.row)} />
      </Line>
    );
  }
  if (!done) return null;
  return <Line className="ed-note" data-done="" data-content=""><b><Icon name="check" size="sm" /></b><span className="ed-note-text">{done.note}</span></Line>;
}

/** 写好的排第几；正在写头一回的，排在最后 */
function numberOf(batch: number, draft: Draft | undefined) {
  const all = draftsIn(batch);
  return (draft ? all.indexOf(draft) : all.length) + 1;
}

function Field() {
  const [text, setText] = useState(typed), field = useRef<HTMLInputElement>(null), pressing = useRef(false);
  useEffect(() => {
    field.current!.focus({ preventScroll: true });
    field.current!.select();
    // 按下去的那一刻先不收：这一格一没，下面的往上挪，手松开时已经不在要点的那一样上了
    const down = (event: PointerEvent) => void (pressing.current = event.target !== field.current);
    const up = () => {
      if (!pressing.current) return;
      pressing.current = false;
      setTimeout(() => document.activeElement !== field.current && keepNote());
    };
    window.addEventListener('pointerdown', down, true);
    window.addEventListener('pointerup', up, true);
    return () => {
      window.removeEventListener('pointerdown', down, true);
      window.removeEventListener('pointerup', up, true);
    };
  }, []);
  return (
    <>
      <input
        ref={field}
        aria-label="标注"
        placeholder="说明哪里不对"
        spellCheck={false}
        autoComplete="off"
        maxLength={LONGEST}
        value={text}
        onChange={({ target }) => {
          setText(target.value);
          typeNote(target.value);
        }}
        onBlur={() => document.hasFocus() && !pressing.current && keepNote()}
        onKeyDown={(event) => {
          if (isComposing(event.nativeEvent) || (event.key !== 'Enter' && event.key !== 'Escape')) return;
          event.preventDefault();
          event.stopPropagation();
          keepNote();
        }}
      />
      <Keycap>↩</Keycap>
    </>
  );
}

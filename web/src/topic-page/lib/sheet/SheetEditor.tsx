// 主题页改一段的框：一行一格，加黑、清单、表都照页上的样子排，不露 MD 的记号。回车添一行、断成两行，行首退格接回上一行；
// ⌘回车存，Esc 取消，⌘Z 一步步退。打了一半的字记在 editing.ts 那一份上，框收走再画出来还在。
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type ClipboardEvent, type KeyboardEvent } from 'react';
import { isComposing, UNDO_TYPING } from '../../../parts';
import { firstSeen, keepTyped } from '../editing';
import { EditorFoot, type EditorProps } from '../Editor';
import { addAfter, back, endOf, enter, isLong, neighbour, paste, remove, type Caret, type Edited } from './edit';
import { did, openSheet, redone, typed, undone, type Sheet } from './history';
import { isSplit, numbersOf, writeSheet, type Row } from './sheet';
import { SheetRows, type SheetActs } from './SheetRows';
import './sheet.css';

/** 光标在哪一格的哪里；end 是选着的那截的末尾 */
function caretIn(field: HTMLTextAreaElement): Caret & { end: number } {
  const [id, col] = field.dataset.cell!.split('.').map(Number);
  return { id: id!, col: col!, at: field.selectionStart, end: field.selectionEnd };
}
const cellAt = (box: HTMLElement, { id, col }: Pick<Caret, 'id' | 'col'>) => box.querySelector<HTMLTextAreaElement>(`[data-cell="${id}.${col}"]`);
const oneLineTall = (field: HTMLElement) => field.clientHeight < parseFloat(getComputedStyle(field).lineHeight) * 1.5;

/** 方向键走到头了，去挨着的哪一格；还没到头的回 null，光标照平常那样走 */
function goTo(rows: readonly Row[], field: HTMLTextAreaElement, key: string): Caret | null {
  const { id, col, at, end } = caretIn(field), size = field.value.length, row = rows.find((one) => one.id === id)!;
  if (at !== end) return null;
  if (key === 'ArrowLeft') return at === 0 ? neighbour(rows, { id, col }, -1) : null;
  if (key === 'ArrowRight') return at === size ? neighbour(rows, { id, col }, 1) : null;
  const down = key === 'ArrowDown', one = oneLineTall(field);
  if ((key !== 'ArrowUp' && !down) || !(one || at === (down ? size : 0))) return null;
  const to = neighbour(rows, { id, col }, down ? 1 : -1, isSplit(row.form));
  return to && one ? { ...to, at } : to;
}

export function SheetEditor({ at, value, label, note, onSave, onCancel }: EditorProps) {
  const [sheet, setSheet] = useState(() => openSheet(at.draft ?? value));
  const box = useRef<HTMLDivElement>(null), { rows } = sheet;
  const change = useCallback((next: (was: Sheet) => Sheet) => setSheet(next), []);
  // 刚打开时的几行，和上次打了一半留下的字
  const started = useRef(rows), left = useRef(at.draft);
  useEffect(() => keepTyped(at, rows === started.current ? left.current : writeSheet(rows)), [at, rows]);
  // 光标该在哪一格：回车、退格、撤销以后挪过去
  useLayoutEffect(() => {
    const { caret } = sheet, field = caret && cellAt(box.current!, caret);
    if (!field) return;
    field.focus();
    const spot = Math.min(caret.at, field.value.length);
    field.setSelectionRange(spot, spot);
  }, [sheet]);
  useLayoutEffect(() => {
    if (!firstSeen(at)) return;
    const field = cellAt(box.current!, endOf(started.current.at(-1)!))!;
    field.focus({ preventScroll: true });
    field.setSelectionRange(field.value.length, field.value.length);
    // 连底下「取消」「保存」那一排一起露出来
    box.current!.scrollIntoView({ block: 'nearest' });
  }, [at]);
  // 菜单栏「编辑 › 撤销」点的；键盘按的 ⌘Z 在下面 key 里
  useEffect(() => {
    const node = box.current!, undo = (event: Event) => {
      event.preventDefault();
      change(undone);
    };
    node.addEventListener(UNDO_TYPING, undo);
    return () => node.removeEventListener(UNDO_TYPING, undo);
  }, [change]);

  const save = () => {
    const text = writeSheet(rows);
    if (!text || (rows === started.current && at.draft === undefined)) onCancel();
    else onSave(text);
  };
  const acts = useMemo<SheetActs>(() => {
    const act = (id: number, edit: (rows: readonly Row[]) => Edited) =>
      change((was) => did(was, endOf(was.rows.find((row) => row.id === id)!), edit(was.rows)));
    return {
      type: (id, col, text, when) => change((was) => typed(was, id, col, text, when)),
      remove: (id) => act(id, (all) => remove(all, id)),
      add: (id) => act(id, (all) => addAfter(all, id)),
    };
  }, [change]);

  const key = (event: KeyboardEvent) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'Escape') {
      event.stopPropagation();
      return onCancel();
    }
    if (event.key === 'Enter' && event.metaKey) {
      event.preventDefault();
      return save();
    }
    if (event.key.toLowerCase() === 'z' && event.metaKey) {
      event.preventDefault();
      event.stopPropagation();
      return change(event.shiftKey ? redone : undone);
    }
    const field = event.target;
    if (!(field instanceof HTMLTextAreaElement) || event.metaKey || event.ctrlKey || event.altKey) return;
    const from = caretIn(field), row = rows.find((one) => one.id === from.id)!;
    let next: Edited | null = null;
    if (event.key === 'Enter' && !isLong(row)) {
      // 选着一截再按回车：和平常一样，选着的先没了
      const kept = from.end > from.at ? field.value.slice(0, from.at) + field.value.slice(from.end) : null;
      next = enter(kept === null ? rows : typed(sheet, from.id, from.col, kept, 0).rows, from);
    } else if (event.key === 'Backspace' && from.at === 0 && from.end === 0) next = back(rows, from);
    else if (!event.shiftKey) {
      const caret = goTo(rows, field, event.key);
      next = caret && { rows, caret };
    }
    if (!next) return;
    event.preventDefault();
    change((was) => did(was, from, next));
  };
  const pasteIn = (event: ClipboardEvent) => {
    const field = event.target;
    if (!(field instanceof HTMLTextAreaElement)) return;
    const from = caretIn(field), next = paste(rows, from, from.end, event.clipboardData.getData('text/plain'));
    if (!next) return;
    event.preventDefault();
    change((was) => did(was, from, next));
  };
  return (
    <div className="tp-editor" ref={box} onKeyDown={key} onPaste={pasteIn}>
      <div className="tp-sh" role="group" aria-label={label}>
        <SheetRows rows={rows} numbers={numbersOf(rows)} acts={acts} />
      </div>
      {/* 记号收在代码块末尾、没露出来的，不解释 */}
      <EditorFoot note={rows.some((row) => row.cells.some((cell) => /〔\d+〕/.test(cell))) ? note : undefined} onSave={save} onCancel={onCancel} />
    </div>
  );
}

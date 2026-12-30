// 改一段时能退回去、再放回来的几步：打字连着的算一步，回车、删行、添行、粘贴各算一步。
// 输入框自带的撤销只认得自己那一格里打的字，拆成一行一格以后要自己记。
import { plain, typeIn, type Caret, type Edited } from './edit';
import { readSheet, type Row } from './sheet';

interface Step {
  rows: readonly Row[];
  caret: Caret;
}
export interface Sheet {
  rows: readonly Row[];
  /** 光标要挪到哪；打着字时不挪 */
  caret: Caret | null;
  past: readonly Step[];
  future: readonly Step[];
  /** 正连着打字的那一格，和上一个字是什么时候打的 */
  burst: { id: number; col: number; when: number } | null;
}

/** 停这么久再打，算另一步（毫秒） */
const PAUSE = 1000;

/** 一个字都没有的（添一段），给一行空的写 */
export function openSheet(text: string): Sheet {
  const rows = readSheet(text);
  return { rows: rows.length ? rows : [plain('')], caret: null, past: [], future: [], burst: null };
}

/** 从第几个字起不一样 */
function firstChange(was: string, now: string): number {
  let i = 0;
  while (i < was.length && was[i] === now[i]) i++;
  return i;
}

/** 不一样的那截到第几个字为止 */
function lastChange(was: string, now: string): number {
  let i = 0;
  while (i < Math.min(was.length, now.length) && was.at(-1 - i) === now.at(-1 - i)) i++;
  return now.length - i;
}
const cellIn = (rows: readonly Row[], { id, col }: Caret) => rows.find((row) => row.id === id)?.cells[col] ?? '';

export function typed(sheet: Sheet, id: number, col: number, text: string, when: number): Sheet {
  const { rows, burst } = sheet, goesOn = burst?.id === id && burst.col === col && when - burst.when < PAUSE;
  const was = rows.find((row) => row.id === id)!.cells[col]!;
  const past = goesOn ? sheet.past : [...sheet.past, { rows, caret: { id, col, at: firstChange(was, text) } }];
  return { rows: typeIn(rows, id, col, text), caret: null, past, future: [], burst: { id, col, when } };
}

/** from 是动手前光标在哪；只挪了光标的不算一步 */
export function did(sheet: Sheet, from: Caret, { rows, caret }: Edited): Sheet {
  if (rows === sheet.rows) return { ...sheet, caret, burst: null };
  return { rows, caret, past: [...sheet.past, { rows: sheet.rows, caret: from }], future: [], burst: null };
}

export function undone(sheet: Sheet): Sheet {
  const back = sheet.past.at(-1);
  if (!back) return sheet;
  // 再放回来时，光标停在放回来的字后面
  const again = { ...back.caret, at: lastChange(cellIn(back.rows, back.caret), cellIn(sheet.rows, back.caret)) };
  return { ...back, past: sheet.past.slice(0, -1), future: [...sheet.future, { rows: sheet.rows, caret: again }], burst: null };
}
export function redone(sheet: Sheet): Sheet {
  const next = sheet.future.at(-1);
  if (!next) return sheet;
  return { ...next, past: [...sheet.past, { rows: sheet.rows, caret: next.caret }], future: sheet.future.slice(0, -1), burst: null };
}

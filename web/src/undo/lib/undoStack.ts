// 撤销记录（第 1 段第 15 张工单，照新原型 状态.js 的 undoStack）：这次打开窗口以来做过的、能撤的几步，最多 100 步（和后台一样多）。
// 撤其实是后台做的：每做一个能撤的操作，后台回一个撤销编号（bridge 的 Undoable），这里记下它、提示条上怎么说、改了哪几条。
// 几个编号可以算一步（新建分类并放进去）：撤的时候倒着撤。⌘Z 撤最近一步；提示条上的「撤销」撤的是它说的那一步。
// 两条路走的是同一份：撤的时候先拿掉，不会一个撤了、另一个又撤一遍；没撤成（后台没开、名字被占了）放回原处，还能再撤。
// 后台说这一步撤过了、记不住了（后台重启过）：拿掉，⌘Z 接着撤更早的一步。
// 知识库的改动不照编号撤，照「哪一回」：记的时候带上自己怎么撤（back）。后来又改动过、撤不了的不留着，不然 ⌘Z 一直停在它这儿；
// 它在知识库的更新记录里还看得到。
// 撤完通知订了的（分类那一份撤了新建、删除要重新要一遍分类），再做这一步挂着的 after（把删掉以前开着的那条重新打开）。
import type { Result, Shell, Undone } from '../../bridge';
import { showToast } from '../../parts';

export interface UndoEntry {
  /** 提示条上「已撤销：」后面那半句，例如「移到废纸篓「…」」 */
  label: string;
  /** 这一步改了哪几条（撤完以后「查看」去哪） */
  items: readonly number[];
  /** 后台的撤销编号，从早到晚 */
  steps: readonly number[];
  /** 撤完以后再做的 */
  after?: (() => void) | undefined;
  /** 不照编号撤的：自己去撤。撤成了回提示条上要接着说的半句，没有就是空的 */
  back?: () => Promise<Result<string>>;
}

export type UndoOutcome =
  | { ok: true; entry: UndoEntry; undone: Undone; note?: string }
  /** gone：这一步后台已经记不住了；failed：没撤成，message 说为什么（这一步还留着） */
  | { ok: false; entry: UndoEntry; reason: 'gone' | 'failed'; message: string };

export const MAX_UNDO = 100;

const stack: UndoEntry[] = [];
const listeners = new Set<(undone: Undone) => void>();

/** 记一步；一个撤销编号都没有（什么都没变）、自己也不会撤的不记，回 null */
export function recordUndo(entry: Omit<UndoEntry, 'steps'> & { steps: readonly (number | null)[] }): UndoEntry | null {
  const steps = entry.steps.filter((step): step is number => step !== null);
  if (steps.length === 0 && !entry.back) return null;
  const kept: UndoEntry = { ...entry, steps };
  stack.push(kept);
  if (stack.length > MAX_UNDO) stack.splice(0, stack.length - MAX_UNDO);
  return kept;
}

/** 撤这一步（提示条上的「撤销」）；已经撤过了（⌘Z 撤了、早就被挤掉了）回 null */
export async function undoEntry(shell: Shell, entry: UndoEntry): Promise<UndoOutcome | null> {
  const at = stack.indexOf(entry);
  if (at < 0) return null;
  stack.splice(at, 1);
  const undone: Undone = { changed: [], categories: false };
  if (entry.back) {
    const result = await entry.back();
    if (!result.ok) {
      if (result.reason === 'offline') stack.splice(Math.min(at, stack.length), 0, entry);
      return { ok: false, entry, reason: 'failed', message: result.reason === 'offline' ? '无法连接后台' : result.message };
    }
    entry.after?.();
    return { ok: true, entry, undone, note: result.value };
  }
  let any = false;
  const steps = [...entry.steps];
  while (steps.length > 0) {
    const step = steps.at(-1)!;
    const result = await shell.undo(step);
    if (!result.ok && result.reason !== 'gone') {
      // 没撤成：还没撤的几个编号留着，放回原处
      stack.splice(Math.min(at, stack.length), 0, { ...entry, steps });
      return { ok: false, entry, reason: 'failed', message: result.reason === 'offline' ? '无法连接后台' : result.message };
    }
    steps.pop();
    if (!result.ok) continue;
    any = true;
    undone.changed = [...new Set([...undone.changed, ...result.value.changed])];
    undone.categories ||= result.value.categories;
  }
  if (!any) return { ok: false, entry, reason: 'gone', message: '此操作已撤销' };
  for (const listener of listeners) listener(undone);
  entry.after?.();
  return { ok: true, entry, undone };
}

/** 别处已经撤了这一步：不再记着它 */
export function dropUndo(entry: UndoEntry): void {
  const at = stack.indexOf(entry);
  if (at >= 0) stack.splice(at, 1);
}

/** ⌘Z：撤最近一步；后台已经记不住的跳过，接着撤更早的。一步都没有了回 null */
export async function undoLatest(shell: Shell): Promise<UndoOutcome | null> {
  for (;;) {
    const entry = stack.at(-1);
    if (!entry) return null;
    const outcome = await undoEntry(shell, entry);
    if (outcome && !(!outcome.ok && outcome.reason === 'gone')) return outcome;
  }
}

/** 撤完一步时告诉我 */
export function subscribeUndone(listener: (undone: Undone) => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/** 记着几步（小测试用） */
export const undoCount = () => stack.length;

/** 全忘掉（小测试用） */
export function forgetUndo() {
  stack.splice(0);
}

/** 提示条上的「撤销」：撤这一步，没撤成用提示条说为什么 */
export async function undoFromToast(shell: Shell, entry: UndoEntry): Promise<void> {
  const outcome = await undoEntry(shell, entry);
  if (outcome && !outcome.ok) showToast(outcome.reason === 'gone' ? '这一步已撤销，或已超出可撤销的范围' : `撤销失败：${outcome.message}`, { icon: 'alert' });
}

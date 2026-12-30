// 标注：指着一批改动里的几处，各写一句哪里不对，一起交给助手照着重做。写好了还没改成的在这里，一扇窗口一份，换页、停下、没答成都还在；
// 照着改好的由后台记在那一处上（EditRow.note），这里就拿掉。同时只有一处开着在写，写着的字不进这一份：打一个字不用整页重画。
import { useSyncExternalStore } from 'react';
import type { AssistantNote, EditBatch } from '../../bridge';
import { createStore } from '../../parts';

export interface Draft extends AssistantNote {
  batch: number;
}

/** 正在写的那一处；was 是它照着改过的那句 */
interface Writing {
  batch: number;
  row: number;
  title: string;
  was: string | null;
}

export interface Notes {
  /** 先写的在前 */
  drafts: readonly Draft[];
  writing: Writing | null;
}

export const notes = createStore<Notes>({ drafts: [], writing: null });
let typing = '';

const others = (row: number) => notes.get().drafts.filter((one) => one.row !== row);
const draftOf = (row: number) => notes.get().drafts.find((one) => one.row === row);

/** 开始写一处；手上还有一处没写完的，先收好。回那一格里先放什么字 */
export function writeNote(at: Writing) {
  keepNote();
  typing = draftOf(at.row)?.text ?? at.was ?? '';
  notes.set({ ...notes.get(), writing: at });
}
export const typed = () => typing;
export const typeNote = (text: string) => void (typing = text);

/** 写完了、点到别处去了：有字的留着，空的、和已经照着改过的一样的不留。改过的还排在原来那个位置 */
export function keepNote() {
  const { drafts, writing } = notes.get(), text = typing.trim();
  if (!writing) return;
  const { was, ...at } = writing, draft = { ...at, text };
  const kept = !text || text === was ? others(at.row) : draftOf(at.row) ? drafts.map((one) => (one.row === at.row ? draft : one)) : [...drafts, draft];
  notes.set({ drafts: kept, writing: null });
}

export const dropNote = (row: number) => notes.set({ ...notes.get(), drafts: others(row) });

/** 后台照着改好了的拿掉，回是哪几处 */
export function settleNotes({ id, rows }: Pick<EditBatch, 'id' | 'rows'>): number[] {
  const { drafts } = notes.get(), said = new Map(rows.map((one) => [one.id, one.note]));
  const met = drafts.filter((one) => one.batch === id && said.get(one.row) === one.text).map((one) => one.row);
  if (met.length) notes.set({ ...notes.get(), drafts: drafts.filter((one) => !met.includes(one.row)) });
  return met;
}

const NONE: readonly Draft[] = [];
let last: { from: readonly Draft[]; batch: number | null; here: readonly Draft[] } = { from: NONE, batch: null, here: NONE };

/** 这一批的几处；没变的还是同一份 */
export function draftsIn(batch: number | null): readonly Draft[] {
  const { drafts } = notes.get();
  if (last.from !== drafts || last.batch !== batch) {
    const here = batch === null ? NONE : drafts.filter((one) => one.batch === batch);
    last = { from: drafts, batch, here: here.length ? here : NONE };
  }
  return last.here;
}

/** 正看着的那一批里写好的几处：跟助手说话时一起交过去。没看着哪一批的是空的 */
export const useNotes = (batch: number | null) => useSyncExternalStore(notes.subscribe, () => draftsIn(batch));

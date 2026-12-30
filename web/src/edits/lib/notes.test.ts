import { beforeEach, expect, test } from 'vitest';
import { draftsIn, dropNote, keepNote, notes, settleNotes, typed, typeNote, writeNote } from './notes';

const at = (row: number, was: string | null = null, batch = 3) => ({ batch, row, title: `第 ${row} 条`, was });
const write = (row: number, text: string, was: string | null = null) => {
  writeNote(at(row, was));
  typeNote(text);
  keepNote();
};
const said = (batch = 3) => draftsIn(batch).map(({ row, text }) => `${row}${text}`);
beforeEach(() => notes.set({ drafts: [], writing: null }));

test('写一处收一处，先写的在前；没写完就去写另一处，手上那句先收好（防：点了另一条，刚打的字没了）', () => {
  writeNote(at(1));
  typeNote(' 放影像 ');
  writeNote(at(2));
  expect([said(), typed()]).toEqual([['1放影像'], '']);
  typeNote('拿出来');
  keepNote();
  expect([said(), notes.get().writing]).toEqual([['1放影像', '2拿出来'], null]);
});

test('点写好的再改：先放着原来的字，改完还排在原来的位置；改空了就没有这句', () => {
  write(1, '放影像');
  write(2, '拿出来');
  writeNote(at(1));
  expect(typed()).toBe('放影像');
  typeNote('放做菜');
  keepNote();
  expect(said()).toEqual(['1放做菜', '2拿出来']);
  write(1, '  ');
  expect(said()).toEqual(['2拿出来']);
  dropNote(2);
  expect(said()).toEqual([]);
});

test('照着改过的那一处再点：放着上回那句，一个字没改就不算又写了一句（防：点开看看，又多出一处标注要发）', () => {
  writeNote(at(1, '放影像'));
  expect(typed()).toBe('放影像');
  keepNote();
  expect(said()).toEqual([]);
  write(1, '还是放做菜', '放影像');
  expect(said()).toEqual(['1还是放做菜']);
});

test('各批的分开；没变的还是同一份（防：打一个字，底下的框跟着重画）', () => {
  write(1, '放影像');
  writeNote(at(9, null, 4));
  typeNote('叫露营');
  keepNote();
  expect([said(3), said(4), draftsIn(null)]).toEqual([['1放影像'], ['9叫露营'], []]);
  const here = draftsIn(3);
  notes.set({ ...notes.get(), writing: at(2) });
  expect(draftsIn(3)).toBe(here);
});

test('照着改好的拿掉，回是哪几处；别的批、话对不上的不动', () => {
  write(1, '放影像');
  write(2, '拿出来');
  const row = (id: number, note: string | null) => ({ id, note }) as Parameters<typeof settleNotes>[0]['rows'][number];
  expect(settleNotes({ id: 4, rows: [row(1, '放影像')] })).toEqual([]);
  expect(settleNotes({ id: 3, rows: [row(1, '放影像'), row(2, null)] })).toEqual([1]);
  expect(said()).toEqual(['2拿出来']);
});

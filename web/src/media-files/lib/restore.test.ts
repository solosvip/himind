// 详情里「从备份恢复」点了以后（备份整理第 10 张）：照整理备份的「决定」把这一条的两类都定成恢复；后台回了就照位置连没连着写，
// 没定成提示条说一声、按钮回到能点；菜单那一项只给只在备份里、还没在恢复的。
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Backup, DetailBackup, Result, TidyDecision } from '../../bridge';

const toasts: string[] = [];
vi.mock('../../parts', () => ({ showToast: (message: string) => void toasts.push(message) }));
const { holdBackup, resetRestore, restoreEntries, restoreItem, startRestore } = await import('./restore');

const backup = (more: Partial<DetailBackup> = {}): DetailBackup => ({
  folder: '收藏/X/@a/一条',
  kinds: ['only', 'broken'],
  images: ['1.webp'],
  videos: ['5.mp4'],
  places: ['t7'],
  restoring: false,
  problem: null,
  ...more,
});

let decided: TidyDecision[][] = [];
let reply: Result<Backup>;
const state = (reachable: boolean) => ({ destinations: [{ id: 't7', name: 'Samsung T7', reachable }] }) as unknown as Backup;

beforeEach(() => {
  resetRestore();
  toasts.length = 0;
  decided = [];
  reply = { ok: true, value: state(false) };
  startRestore({
    backup: {
      state: async () => reply,
      tidy: {
        decide: async (decisions: readonly TidyDecision[]) => {
          decided.push([...decisions]);
          return reply;
        },
      },
    },
  } as never);
});
afterEach(() => resetRestore());

test('点了：两类一起定成恢复；在恢复的不再给菜单那一项，再点也不重发', async () => {
  holdBackup(7, backup());
  expect(restoreEntries(7, { image: '1.webp' }).map((one) => ('label' in one ? one.label : ''))).toEqual(['从备份恢复']);
  const going = restoreItem(7);
  expect(restoreEntries(7, { image: '1.webp' })).toEqual([]);
  void restoreItem(7);
  await going;
  expect(decided).toEqual([
    [
      { kind: 'only', folder: '收藏/X/@a/一条', choice: 'restore' },
      { kind: 'broken', folder: '收藏/X/@a/一条', choice: 'restore' },
    ],
  ]);
  expect(toasts).toEqual([]);
});

test('没定成：提示条说一声，按钮回到能点', async () => {
  holdBackup(7, backup());
  reply = { ok: false, reason: 'failed', message: '已开始从备份删除，无法撤销' };
  await restoreItem(7);
  expect(toasts).toEqual(['未能恢复：已开始从备份删除，无法撤销']);
  expect(restoreEntries(7, { image: '1.webp' }).map((one) => ('label' in one ? one.label : ''))).toEqual(['从备份恢复']);
  reply = { ok: false, reason: 'offline', message: '' };
  await restoreItem(7);
  expect(toasts.at(-1)).toBe('无法连接后台，未能恢复');
});

test('菜单那一项：不在这一条备份里的文件、别的收藏、详情关了都没有；没成的能再点', () => {
  holdBackup(7, backup());
  expect(restoreEntries(7, { image: '2.webp' })).toEqual([]);
  expect(restoreEntries(8, { image: '1.webp' })).toEqual([]);
  expect(restoreEntries(7, { video: '5.mp4' }).length).toBe(1);
  holdBackup(7, backup({ restoring: true, problem: '备份中没有此文件' }));
  expect(restoreEntries(7, { image: '1.webp' }).length).toBe(1);
  holdBackup(7, null);
  expect(restoreEntries(7, { image: '1.webp' })).toEqual([]);
});

// 取回来一下就没成：后台回话后来的第一份详情已经带着原因（中间「定上了、没原因」那一份没赶上），重试又是同一个原因
test('后台回了以后来的详情照它画：一下就没成的写原因，重试同一个原因也写', async () => {
  const label = () => restoreEntries(7, { image: '1.webp' }).map((one) => ('label' in one ? one.label : ''));
  const failed = backup({ restoring: true, problem: '备份中没有此文件' });
  holdBackup(7, backup());
  await restoreItem(7);
  expect(label()).toEqual([]);
  holdBackup(7, failed);
  expect(label()).toEqual(['从备份恢复']);
  await restoreItem(7);
  expect(decided.length).toBe(2);
  expect(label()).toEqual([]);
  holdBackup(7, failed);
  expect(label()).toEqual(['从备份恢复']);
});

test('后台还没回话时来的、带着上回原因的详情不算：仍在恢复', async () => {
  holdBackup(7, backup({ restoring: true, problem: '备份中没有此文件' }));
  let answer: (value: Result<Backup>) => void = () => {};
  startRestore({ backup: { state: async () => reply, tidy: { decide: () => new Promise<Result<Backup>>((done) => (answer = done)) } } } as never);
  const going = restoreItem(7);
  holdBackup(7, backup({ restoring: true, problem: '备份中没有此文件' }));
  expect(restoreEntries(7, { image: '1.webp' })).toEqual([]);
  answer({ ok: true, value: state(true) });
  await going;
  expect(restoreEntries(7, { image: '1.webp' })).toEqual([]);
});

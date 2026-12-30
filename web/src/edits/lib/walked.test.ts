// 走到知识库里去看的是哪一处（助手第 08 张）：认得出是哪一处，离开那一页就忘。
import { beforeEach, expect, test, vi } from 'vitest';
import type { EditKnown, EditRow } from '../../bridge';
import { leaveWalked, rowAt, walked, walkTo } from './walked';

const opened = vi.hoisted(() => vi.fn());
vi.mock('../../topic-page', () => ({ openTopic: opened }));
beforeEach(() => {
  opened.mockClear();
  walked.set(null);
});

const row = (id: number, known: Partial<EditKnown> | null, state: EditRow['state'] = 'done') =>
  ({ id, state, known: known && { topic: 'n1', name: '手冲咖啡', claim: null, said: null, section: null, passage: null, ...known } }) as EditRow;
const to = { batch: 7, row: null, topic: 'n1', claim: 's1' };

test('从聊天里来的只知道在哪一句：同一句改过几回，看最后那一回；撤了的不算', () => {
  const rows = [row(1, { claim: 's1' }), row(2, { claim: 's2' }), row(3, { claim: 's1' }), row(4, { claim: 's1' }, 'undone'), row(5, null)];
  expect(rowAt({ rows }, to)?.id).toBe(3);
  expect(rowAt({ rows }, { ...to, claim: 's9' })).toBeUndefined();
  expect(rowAt({ rows }, { ...to, row: 4 })?.id, '认准了是哪一处的，撤了也还是它').toBe(4);
});

test('去看它：已经在那一页的不换页（防：改完一句，整页重走一遍）', () => {
  walkTo(to, 'n1');
  expect([opened.mock.calls.length, walked.get()]).toEqual([0, to]);
  walkTo(to, 'n2');
  expect(opened.mock.calls).toEqual([['n1', 's1']]);
});

test('换到别的页、别的主题就忘掉，还在那一页的留着（防：下回再来还划着）', () => {
  walkTo(to, 'n1');
  leaveWalked('n1');
  expect(walked.get()).toEqual(to);
  leaveWalked('n2');
  expect(walked.get()).toBeNull();
  walkTo(to, 'n1');
  leaveWalked(undefined);
  expect(walked.get()).toBeNull();
});

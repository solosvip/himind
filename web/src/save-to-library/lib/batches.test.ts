import { describe, expect, it } from 'vitest';
import type { ExtractJob } from '../../bridge';
import { createBatches } from './batches';

const job = (id: string, state: ExtractJob['state']): ExtractJob => ({
  id, key: `x/${id}`, title: '手冲咖啡怎么冲', directions: ['d1'], state, at: '2026-12-20T02:28:00Z', ahead: 0,
  doing: null, waits: null, until: null, why: null, made: [], nothing: [], missed: [], dropped: [], unseen: 0, unheard: 0, grew: [], waiting: null,
  unplaced: null,
});

describe('一次存了几条：全做完了才交出来', () => {
  it('做完一件记一件，最后一件做完交出整批，以后不再交（防：一条弹一回）', () => {
    const batches = createBatches();
    batches.add(['a', 'b']);
    expect(batches.has('a')).toBe(true);
    expect(batches.settle([job('b', 'queued'), job('a', 'done')])).toEqual([]);
    expect(batches.settle([job('b', 'failed'), job('a', 'done')]).map((one) => one.map((j) => j.id))).toEqual([['a', 'b']]);
    expect(batches.has('a')).toBe(false);
    expect(batches.settle([job('b', 'failed'), job('a', 'done')])).toEqual([]);
  });

  it('一条的不成批', () => {
    const batches = createBatches();
    batches.add(['a']);
    expect(batches.has('a')).toBe(false);
  });

  it('进度还没列出新开的这几件时不算齐；见过以后挤出名单的算做完（防：刚点开始就说完了；三十条以上永远说不出来）', () => {
    const batches = createBatches();
    batches.add(['a', 'b']);
    expect(batches.settle([job('z', 'done')])).toEqual([]);
    expect(batches.settle([job('a', 'done'), job('b', 'splitting')])).toEqual([]);
    expect(batches.settle([job('b', 'done')]).map((one) => one.map((j) => j.id))).toEqual([['a', 'b']]);
  });

  it('做完的重试又跑起来了：等它再做完；同一件后来又存了，归新的那一批', () => {
    const batches = createBatches();
    batches.add(['a', 'b']);
    batches.settle([job('a', 'failed'), job('b', 'splitting')]);
    expect(batches.settle([job('a', 'queued'), job('b', 'done')])).toEqual([]);
    batches.add(['b', 'c']);
    expect(batches.settle([job('a', 'done'), job('b', 'splitting'), job('c', 'queued')]).map((one) => one.map((j) => j.id))).toEqual([['a']]);
  });
});

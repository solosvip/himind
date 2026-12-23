// 整理备份的规则（备份整理第 04 张）：全选（含筛选、去掉个别、原网站没有的不跟着选）、定怎么办、只发改了的。
import { describe, expect, it } from 'vitest';
import type { TidyItem } from '../../bridge';
import {
  allState,
  choiceOf,
  choicesOf,
  decide,
  failedOf,
  decisionsOf,
  failedAfter,
  leavingFailed,
  isEmpty,
  matches,
  pickRange,
  planOf,
  startEdits,
  toDifference,
  toggleAll,
  toggleOne,
  undecide,
  type Difference,
  type Edits,
  type Picked,
} from './model';

const one = (folder: string, more: Partial<TidyItem> = {}): Difference =>
  toDifference({
    kind: 'only', folder, id: null, source: 'x', title: folder, images: 1, videos: 0, files: 0, whole: false, bytes: 10, at: new Date(0), lost: false,
    places: ['T7'], choice: null, due: null, problem: null, ...more,
  });
const NONE: Picked = new Map();
const NO_EDITS: Edits = new Map();
const keys = (map: ReadonlyMap<string, unknown>) => [...map.keys()];

describe('全选', () => {
  const shown = [one('a'), one('b'), one('c')];
  it('一条没勾、勾着一部分、全勾着', () => {
    expect(allState(shown, NONE)).toBe(false);
    expect(allState(shown, new Map([['only:a', 'one']]))).toBe('mixed');
    expect(allState(shown, toggleAll(shown, NONE))).toBe(true);
    expect(allState([], NONE)).toBe(false);
  });
  it('勾着一部分时点全选：全勾上；全勾上了再点：全去掉', () => {
    const all = toggleAll(shown, new Map([['only:b', 'one']]));
    expect([...all]).toEqual([['only:b', 'one'], ['only:a', 'all'], ['only:c', 'all']]);
    expect(toggleAll(shown, all).size).toBe(0);
  });
  it('全选只管筛出来的：没筛出来的勾着就还勾着（防：换了筛选，别处勾好的被一起去掉）', () => {
    const picked = toggleAll(shown.slice(0, 2), new Map([['only:c', 'one']]));
    expect(keys(picked).sort()).toEqual(['only:a', 'only:b', 'only:c']);
    expect(keys(toggleAll(shown.slice(0, 2), picked))).toEqual(['only:c']);
  });
  it('全选以后去掉一条：是勾着一部分', () => {
    expect(allState(shown, toggleOne('only:b', toggleAll(shown, NONE)))).toBe('mixed');
  });
  it('按着 ⇧ 点：从上一条到这一条，往上往下都行；没有上一条就只勾这一条', () => {
    expect(keys(pickRange(shown, 'only:c', 'only:a', NONE))).toEqual(['only:a', 'only:b', 'only:c']);
    expect(keys(pickRange(shown, null, 'only:b', NONE))).toEqual(['only:b']);
    expect(keys(pickRange(shown, '筛掉了的', 'only:b', NONE))).toEqual(['only:b']);
  });
});

describe('定怎么办', () => {
  const lost = one('lost', { lost: true });
  const all = [one('a'), lost, one('b')];
  it('全选以后从备份删除：原网站也没有了的不跟着删，还勾着、数得出跳过几条（防：顺手删掉最后一份）', () => {
    const { edits, picked, skipped } = decide(all, toggleAll(all, NONE), 'delete', NO_EDITS);
    expect([...edits]).toEqual([['only:a', 'delete'], ['only:b', 'delete']]);
    expect(keys(picked)).toEqual(['only:lost']);
    expect(skipped).toEqual({ lost: 1, missing: 0 });
  });
  it('自己点上的那条：从备份删除照办；全选以后去掉再自己点上，算自己点的', () => {
    const { edits, picked, skipped } = decide(all, toggleOne('only:lost', NONE), 'delete', NO_EDITS);
    expect([...edits]).toEqual([['only:lost', 'delete']]);
    expect([picked.size, skipped.lost]).toEqual([0, 0]);
    const again = toggleOne('only:lost', toggleOne('only:lost', toggleAll(all, NONE)));
    expect(decide(all, again, 'delete', NO_EDITS).edits.get('only:lost')).toBe('delete');
  });
  it('按着 ⇧ 连着选的和全选一样：原网站已没有的不跟着删；先自己点过的照算自己点的（防：⇧ 选一大段顺手删掉最后一份）', () => {
    const ranged = decide(all, pickRange(all, 'only:a', 'only:b', NONE), 'delete', NO_EDITS);
    expect([ranged.edits.has('only:lost'), ranged.skipped.lost]).toEqual([false, 1]);
    const clicked = pickRange(all, 'only:a', 'only:b', toggleOne('only:lost', NONE));
    expect(decide(all, clicked, 'delete', NO_EDITS).edits.get('only:lost')).toBe('delete');
  });
  it('恢复、只留在备份：全选带上的都算', () => {
    expect(decide(all, toggleAll(all, NONE), 'restore', NO_EDITS).edits.size).toBe(3);
    expect(decide(all, toggleAll(all, NONE), 'keep', NO_EDITS).picked.size).toBe(0);
  });
  it('改主意：后一回的算；没勾的照旧', () => {
    const first = decide(all, toggleOne('only:a', toggleOne('only:b', NONE)), 'keep', NO_EDITS).edits;
    expect([...decide(all, toggleOne('only:a', NONE), 'delete', first).edits]).toEqual([['only:a', 'delete'], ['only:b', 'keep']]);
  });
  it('本机异常只能从备份恢复；备份中也没有的恢复时跳过、还勾着（防：硬盘出错时把备份里最后一份删了；点了恢复却取不回来）', () => {
    const broken = one('坏', { kind: 'broken' });
    const gone = one('没备份', { kind: 'broken', places: [] });
    expect(choicesOf('broken')).toEqual(['restore']);
    for (const choice of ['delete', 'keep'] as const) expect(decide([broken], toggleOne('broken:坏', NONE), choice, NO_EDITS).edits.size).toBe(0);
    const { edits, picked, skipped } = decide([broken, gone], toggleAll([broken, gone], NONE), 'restore', NO_EDITS);
    expect([[...edits], keys(picked), skipped]).toEqual([[['broken:坏', 'restore']], ['broken:没备份'], { lost: 0, missing: 1 }]);
  });
  it('只给看的两类什么都不能选', () => {
    for (const kind of ['local', 'updated'] as const) {
      expect(choicesOf(kind)).toEqual([]);
      expect(decide([one('x', { kind })], toggleOne(`${kind}:x`, NONE), 'restore', NO_EDITS).edits.size).toBe(0);
    }
  });
  it('一上来只有本机异常（还没定、备份里有）的定好了「从备份恢复」，仅在备份的一条不替用户定', () => {
    const items = [one('a'), one('坏', { kind: 'broken' }), one('没备份', { kind: 'broken', places: [] }), one('定过', { kind: 'broken', choice: 'restore' })];
    expect([...startEdits(items)]).toEqual([['broken:坏', 'restore']]);
  });
});

describe('只发改了的', () => {
  const kept = one('kept', { choice: 'keep' });
  const failed = one('failed', { choice: 'restore', problem: '本机空间不足' });
  const fresh = one('fresh');
  const all = [kept, failed, fresh];
  it('后台记着的照显示；没改过的不发（防：打开看一眼、点了开始，把以前定的又发一遍）', () => {
    expect(choiceOf(kept, NO_EDITS)).toBe('keep');
    expect(decisionsOf(all, NO_EDITS)).toEqual([]);
    expect(isEmpty(planOf(all, NO_EDITS))).toBe(true);
    expect(isEmpty(planOf(all, new Map([['only:kept', 'keep']])))).toBe(true);
  });
  it('改主意、去掉定的、没做成的再选一回（重试）都发；去掉定的在清单里算「取消」', () => {
    const edits = new Map([...undecide(kept, NO_EDITS), ['only:failed', 'restore'], ['only:fresh', 'delete']] as const);
    expect(decisionsOf(all, edits)).toEqual([
      { kind: 'only', folder: 'kept', choice: null },
      { kind: 'only', folder: 'failed', choice: 'restore' },
      { kind: 'only', folder: 'fresh', choice: 'delete' },
    ]);
    expect(planOf(all, edits)).toMatchObject({ cancel: 1, restore: { count: 1 }, delete: { count: 1 } });
  });
  it('没定过的去掉：什么都不发', () => {
    expect(decisionsOf(all, undecide(fresh, NO_EDITS))).toEqual([]);
  });
  it('上回恢复没成、这回没动过的算「未能恢复」，不算要恢复；再选一回恢复是重试、点 × 是不恢复了（防：写着从备份恢复，其实不会再试）', () => {
    expect([kept, failed, fresh].map((each) => failedOf(each, NO_EDITS))).toEqual([false, true, false]);
    expect(isEmpty(planOf(all, NO_EDITS))).toBe(true);
    const again: Edits = new Map([[failed.key, 'restore']]);
    expect(failedOf(failed, again)).toBe(false);
    expect(decisionsOf(all, again)).toEqual([{ kind: 'only', folder: 'failed', choice: 'restore' }]);
    expect(decisionsOf(all, undecide(failed, NO_EDITS))).toEqual([{ kind: 'only', folder: 'failed', choice: null }]);
  });
  it('整理时算没成几条：这一回挪出「没恢复成」的几条；做完列出来还带着原因的是这一回没成的（防：被拒的写成已恢复）', () => {
    const again: Edits = new Map([[failed.key, 'restore'], [fresh.key, 'restore']]);
    expect([leavingFailed(all, again), leavingFailed(all, NO_EDITS), leavingFailed(all, undecide(failed, NO_EDITS))]).toEqual([1, 0, 1]);
    const after = new Map([[fresh.key, { ...fresh, choice: 'restore' as const, problem: '此收藏已重新收藏，无法整条恢复' }]]);
    expect([failedAfter(all, again, after), failedAfter(all, again, new Map())]).toEqual([1, 0]);
  });
});

describe('筛选和清单', () => {
  it('按来源、按有什么筛；两样都要对得上', () => {
    const video = one('v', { source: 'youtube', images: 0, videos: 1 });
    const whole = one('w', { whole: true, videos: 1 });
    expect(matches(video, { source: null, part: 'video' })).toBe(true);
    expect(matches(video, { source: 'x', part: 'video' })).toBe(false);
    expect(matches(video, { source: 'youtube', part: 'image' })).toBe(false);
    expect([matches(whole, { source: 'x', part: 'whole' }), matches(one('a'), { source: null, part: 'whole' })]).toEqual([true, false]);
    const file = one('f', { source: 'file', images: 0, files: 1 });
    expect([matches(file, { source: null, part: 'file' }), matches(one('a'), { source: null, part: 'file' })]).toEqual([true, false]);
  });
  it('开始前的清单：几条、多大（不知道多大的算 0），删的里面有几条原网站也没有了；没定的不算', () => {
    const all = [one('a', { bytes: 5 }), one('b', { lost: true, bytes: 7 }), one('c'), one('d', { bytes: null })];
    const plan = planOf(all, new Map([['only:a', 'delete'], ['only:b', 'delete'], ['only:d', 'restore']]));
    expect(plan).toEqual({ restore: { count: 1, bytes: 0 }, keep: { count: 0, bytes: 0 }, delete: { count: 2, bytes: 12 }, cancel: 0, deleteLost: 1 });
  });
});

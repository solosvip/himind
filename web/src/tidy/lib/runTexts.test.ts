// 确认、整理那一步上面三行写什么、下面每一条做完写什么（备份整理第 05、06 张）。
import { describe, expect, it } from 'vitest';
import type { TidyItem } from '../../bridge';
import { toDifference, type Plan } from './model';
import type { Progress, Step } from './progress';
import { resultOf, runRows, type Place, type RunInput } from './runTexts';

const ZERO = { count: 0, bytes: 0 };
const plan = (more: Partial<Plan> = {}): Plan => ({ restore: ZERO, keep: ZERO, delete: ZERO, cancel: 0, deleteLost: 0, ...more });
const T7: Place = { name: 'T7', reachable: true, added: 87_000_000 };
const NAS: Place = { name: 'NAS', reachable: false, added: null };
const step = (state: Step['state'], more: Partial<Step> = {}): Step => ({ state, value: 0, count: 0, failed: 0, ...more });
const progress = (more: Partial<Progress> = {}): Progress => ({
  restore: step('none'), backup: step('none'), erase: step('none'), done: false, message: null, eraseMessage: null, ...more,
});
const input = (more: Partial<RunInput> = {}): RunInput => ({ plan: plan(), when: 'later', progress: null, places: [T7], day: '12月12日', ...more });
const texts = (more: Partial<RunInput>) => runRows(input(more)).map((row) => row.text);

describe('上面三行', () => {
  it('没开始：要做的写做什么；7 天后删的写哪天前能撤销，删了就无法恢复（防：以为删了还能找回来）', () => {
    const rows = runRows(input({ plan: plan({ restore: { count: 2, bytes: 3_000_000 }, delete: { count: 8, bytes: 124_000_000 } }) }));
    expect(rows.map((row) => [row.name, row.sum, row.none])).toEqual([['恢复到本机', '2 条 · 3 MB', false], ['备份', '', true], ['从备份删除', '8 条 · 124 MB', false]]);
    expect(rows.map((row) => row.text)).toEqual([
      '从备份取回，放到资料库中原来的位置', '12月12日删除前，先备份到「T7」', '12月12日前可撤销；之后从所有备份版本中删除，无法恢复',
    ]);
    expect(texts({ plan: plan({ delete: { count: 1, bytes: 1 } }), when: 'now' })[2]).toBe('立即从所有备份版本中删除，无法恢复');
  });

  it('只恢复的：备份那一行写恢复完自动备份一次（防：写着无需备份，其实后台接着备份）；什么都不做写无需备份', () => {
    expect(texts({ plan: plan({ restore: { count: 1, bytes: 1 } }) })[1]).toBe('恢复完成后自动备份一次');
    expect(texts({ plan: plan({ keep: { count: 1, bytes: 1 } }) })[1]).toBe('没有要删除的内容，无需备份');
  });

  it('恢复等着：后台说了原因照写；没说、又没有连着的备份位置，写连接后开始（防：硬盘没接，写成等别的备份）', () => {
    const restore = plan({ restore: { count: 2, bytes: 1 } });
    const idle = progress({ restore: step('idle') });
    expect(texts({ plan: restore, progress: idle })[0]).toBe('等待当前备份任务完成后开始');
    expect(texts({ plan: restore, progress: idle, places: [NAS] })[0]).toBe('备份位置连接后开始');
    expect(texts({ plan: restore, progress: { ...idle, message: '「T7」：本机储存空间不足' } })[0]).toBe('「T7」：本机储存空间不足');
  });

  it('恢复做完：写恢复了几条；有没成的写几条没成、标红', () => {
    const restore = plan({ restore: { count: 3, bytes: 1 } });
    expect(texts({ plan: restore, progress: progress({ restore: step('done', { count: 3 }) }) })[0]).toBe('已恢复 3 条');
    const failed = runRows(input({ plan: restore, progress: progress({ restore: step('failed', { count: 2, failed: 1 }) }) }))[0]!;
    expect([failed.text, failed.tone]).toEqual(['已恢复 2 条，1 条未能恢复，可在「整理备份」中重试', 'error']);
    expect(texts({ plan: restore, progress: progress({ restore: step('failed', { count: 0, failed: 3 }) }) })[0], '一条没成：不写已恢复 0 条').toBe(
      '3 条未能恢复，可在「整理备份」中重试',
    );
  });

  it('立即删：备份做完写备份到哪、新增多少，没连上的写连上后自动备份；删完写释放多少', () => {
    const drop = plan({ delete: { count: 2, bytes: 124_000_000 } });
    const done = progress({ backup: step('done'), erase: step('done') });
    expect(texts({ plan: drop, when: 'now', progress: done, places: [T7, NAS] }).slice(1)).toEqual([
      '已备份到「T7」，新增 87 MB；「NAS」连接后自动备份', '已删除，释放约 124 MB',
    ]);
  });

  it('立即删、删不掉：删除那一行标黄写后台说的原因、会再试（防：一直写备份完成后开始删除）', () => {
    const why = '「T7」：此位置不允许删除文件，可能已开启防删除保护';
    const blocked = progress({ erase: step('attention'), eraseMessage: why });
    const row = runRows(input({ plan: plan({ delete: { count: 2, bytes: 1 } }), when: 'now', progress: blocked }))[2]!;
    expect([row.text, row.tone]).toEqual([`${why}，稍后自动重试`, 'warn']);
  });
});

describe('下面每一条做完写什么', () => {
  const one = toDifference({
    kind: 'only', folder: '收藏/1', source: 'x', title: '一条', images: 1, videos: 0, files: 0, whole: false, bytes: 1, at: new Date(2026, 10, 30),
    lost: false, places: ['a'], choice: null, due: null, problem: null, id: 1,
  } satisfies TidyItem);
  const at = { when: 'later' as const, day: '12月12日' };
  it('7 天后删的：开始了就写哪天删（不打勾：还没删）', () => {
    expect(resultOf(one, 'delete', { ...at, progress: progress(), after: null })).toEqual({ text: '12月12日删除', icon: 'clock', mark: 'later' });
  });
  it('恢复：有没成的，没列出来以前不写已恢复；列出来还带着原因的写未能恢复、原因标红', () => {
    const failed = progress({ restore: step('failed', { failed: 1 }) });
    expect(resultOf(one, 'restore', { ...at, progress: failed, after: null })).toBeNull();
    const after = new Map([[one.key, { ...one, choice: 'restore' as const, problem: '此收藏已重新收藏，无法整条恢复' }]]);
    expect(resultOf(one, 'restore', { ...at, progress: failed, after })).toMatchObject({ text: '未能恢复', mark: 'failed', problem: '此收藏已重新收藏，无法整条恢复' });
    expect(resultOf(one, 'restore', { ...at, progress: failed, after: new Map() })?.text).toBe('已恢复');
  });
});

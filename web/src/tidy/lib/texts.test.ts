import { describe, expect, it } from 'vitest';
import type { TidyCounts, TidyItem } from '../../bridge';
import { toDifference, type Difference, type Plan } from './model';
import { barText, deleteLine, keepText, lineText, planText, problemText, tidyLine } from './texts';

const now = new Date(2026, 11, 5, 10);
const one = (more: Partial<TidyItem> = {}): Difference =>
  toDifference({
    kind: 'only', folder: '收藏/1', id: 1, source: 'x', title: '一条', images: 8, videos: 1, files: 0, whole: false, bytes: 3_100_000,
    at: new Date(2026, 10, 30, 9), lost: false, places: ['a'], choice: null, due: null, problem: null, ...more,
  });
const ONE_PLACE = new Map([['a', 'T7']]);
const TWO_PLACES = new Map([['a', 'T7'], ['b', 'NAS']]);
const counts = (more: Partial<TidyCounts> = {}): TidyCounts => ({
  only: 0, broken: 0, kept: 0, restoring: 0, failed: 0, deleting: 0, due: null, message: null, eraseMessage: null, ...more,
});
const ZERO = { count: 0, bytes: 0 };
const plan = (more: Partial<Plan> = {}): Plan => ({ restore: ZERO, keep: ZERO, delete: ZERO, cancel: 0, deleteLost: 0, ...more });

describe('一条下面那行小字', () => {
  it('来源、有什么、多大、什么时候删的；只有一个备份位置时不写在哪（防：一个位置也写一遍，挤掉别的）', () => {
    expect(lineText(one(), now, ONE_PLACE)).toBe('X · 图片 8 张 · 视频 1 个 · 3.1 MB · 11月30日从本机删除');
  });
  it('有几个备份位置时写在哪几个里；位置已移除的照样写出来（防：不知道删的是哪一份）', () => {
    expect(lineText(one({ places: ['a', 'b'] }), now, TWO_PLACES)).toBe('X · 图片 8 张 · 视频 1 个 · 3.1 MB · 11月30日从本机删除 · 在「T7」「NAS」');
    expect(lineText(one({ places: ['c'] }), now, TWO_PLACES)).toMatch(/在「已移除的备份位置」$/);
  });
  it('整条删了的写整条收藏；大小不知道的不写；本机异常写发现的日子', () => {
    expect(lineText(one({ whole: true, videos: 0, bytes: null }), now, ONE_PLACE)).toBe('X · 整条收藏 · 图片 8 张 · 11月30日从本机删除');
    expect(lineText(one({ kind: 'broken' }), now, ONE_PLACE)).toMatch(/11月30日发现$/);
  });
  it('标红的：上回没做成的照后台写的原因；备份里也没有的本机异常说能从原网站重新下载；别的不写', () => {
    expect(problemText(one({ problem: '本机储存空间不足' }))).toBe('本机储存空间不足');
    expect(problemText(one({ kind: 'broken', places: [] }))).toBe('备份中没有，可从原网站重新下载');
    expect(problemText(one())).toBeNull();
  });
});

describe('拖进来的文件那一条', () => {
  it('写几个视频、几张图、几个文件；来源名字和它重着的不写两遍（防：「图片 · 图片 1 张」）', () => {
    const local = (source: string, more: Partial<TidyItem>) => lineText(one({ kind: 'broken', source, images: 0, videos: 0, ...more }), now, ONE_PLACE);
    expect(local('file', { files: 1 })).toBe('文件 1 个 · 3.1 MB · 11月30日发现');
    expect(local('image', { images: 1 })).toBe('图片 1 张 · 3.1 MB · 11月30日发现');
    expect(local('video', { videos: 1 })).toBe('视频 1 个 · 3.1 MB · 11月30日发现');
    // 别的来源照旧写在前面；这一条里没有原件（只丢了记录）的也写是哪一栏
    expect(local('youtube', { videos: 1 })).toBe('YouTube · 视频 1 个 · 3.1 MB · 11月30日发现');
    expect(local('file', {})).toBe('文件 · 3.1 MB · 11月30日发现');
  });
});

describe('页脚和下面那一排', () => {
  it('页脚写这一回改了几条；一条没改写尚未选择（防：点下一步以前不知道要做什么）', () => {
    expect(planText(plan())).toBe('尚未选择处理方式');
    expect(planText(plan({ restore: { count: 2, bytes: 1 }, delete: { count: 8, bytes: 1 }, cancel: 1 }))).toBe('恢复 2 条，删除 8 条，取消 1 条的处理方式');
  });
  it('确认那一步的页脚只说上面三行不说的：只留在备份几条、取消几条', () => {
    expect(keepText(plan({ keep: { count: 3, bytes: 1 }, cancel: 1, restore: { count: 2, bytes: 1 } }))).toBe('3 条只留在备份，不做更改，取消 1 条的处理方式');
    expect(keepText(plan({ restore: { count: 2, bytes: 1 } }))).toBe('');
  });
  it('下面那一排：跳过了的先说（原网站已没有的、备份里也没有的），再说选了几条多大', () => {
    expect(barText({ count: 3, bytes: 0 }, { lost: 2, missing: 0 })).toBe('已跳过 2 条原网站已不存在的内容，如需删除请单独选择');
    expect(barText({ count: 0, bytes: 0 }, { lost: 0, missing: 1 })).toBe('已跳过 1 条备份中没有的内容');
    expect(barText({ count: 6, bytes: 87_000_000 }, { lost: 0, missing: 0 })).toBe('已选 6 条 · 87 MB');
    expect(barText(ZERO, { lost: 0, missing: 0 })).toBe('选择要处理的内容');
  });
});

describe('备份页那一行', () => {
  it('旧后台（没有差异）、什么都没有：不出这一行', () => {
    expect(tidyLine(null)).toBeNull();
    expect(tidyLine(counts())).toBeNull();
  });
  it('有要定的：标题写几处不同，小字分开写；本机异常标黄、没恢复成的标红（防：文件丢了也是一片好）', () => {
    expect(tidyLine(counts({ only: 21, broken: 1, failed: 1 }))).toEqual({
      label: '备份与本机有 22 处不同', desc: '仅在备份 21 条 · 本机异常 1 条 · 1 条未能恢复', tone: 'error',
    });
    expect(tidyLine(counts({ only: 29, broken: 1 }))?.tone).toBe('warn');
    expect(tidyLine(counts({ only: 3 }))).toEqual({ label: '备份与本机有 3 处不同', desc: '仅在备份 3 条' });
  });
  it('没有要定的，但有正在恢复、只留在备份的：标题说头一样，小字不再说一遍（防：选了只留在备份以后再也改不了主意）', () => {
    expect(tidyLine(counts({ restoring: 2, kept: 1 }))).toEqual({ label: '正在从备份恢复 2 条', desc: '1 条只留在备份' });
    expect(tidyLine(counts({ kept: 4 }))).toEqual({ label: '4 条只留在备份', desc: '' });
  });
  it('后台停下了：原因接在小字后面，标黄（防：一直写正在恢复，其实没连上）', () => {
    expect(tidyLine(counts({ restoring: 2, message: '备份位置未连接，连接后继续' }))).toEqual({
      label: '正在从备份恢复 2 条', desc: '备份位置未连接，连接后继续', tone: 'warn',
    });
  });
  it('等着删的：没到期写哪天删、能撤销；过了期限写下次备份时删；多大还没列出来不写', () => {
    expect(deleteLine(8, new Date(2026, 11, 12, 10), 124_000_000, now)).toEqual({ label: '8 条将于 12月12日从备份删除', desc: '约 124 MB，删除前可撤销' });
    expect(deleteLine(1, new Date(2026, 11, 1), null, now)).toEqual({ label: '1 条等待从备份删除', desc: '下次备份时删除，删除前可撤销' });
  });
  it('删不掉的：写后台说的原因、标黄（防：存储桶开了防删除，一直写着下次备份时删）', () => {
    expect(deleteLine(2, new Date(2026, 11, 1), 5_000_000, now, '「NAS」：此位置不允许删除文件，可能已开启防删除保护')).toEqual({
      label: '2 条等待从备份删除', desc: '「NAS」：此位置不允许删除文件，可能已开启防删除保护，稍后自动重试', tone: 'warn',
    });
  });
});

import { describe, expect, it } from 'vitest';
import type { HiGitHubImport, HiGitHubLook } from '../../bridge';
import { importedLine, lookFacts, readmesLine } from './higithubState';

const now = new Date(2026, 11, 24, 10, 0);
const state = (some: Partial<HiGitHubImport> = {}): HiGitHubImport => ({
  phase: 'done', total: 357, done: 357, added: 345, had: 12, unreadable: 0, message: null, left: 0, missing: 0, paused: false, held: null, until: null, ...some,
});

describe('从 HiGitHub 导入那一组写什么（GitHub这条线第 06 张）', () => {
  it('导到哪了：在导写第几个、进度；导完写添了几个，没有的不说；停住了红字写为什么、怎么接着', () => {
    expect(importedLine(state({ phase: 'idle' })).mark).toBe('idle');
    expect(importedLine(state({ phase: 'running', done: 100, added: 88 }))).toMatchObject({
      label: '正在导入：100 / 357 个项目', desc: '已添加 88 个，12 个已在 himind 中；导入期间可正常使用', mark: 'progress', progress: (100 / 357) * 100,
    });
    expect(importedLine(state({ phase: 'running', total: 0, done: 0 })).progress).toBe(0);
    expect(importedLine(state({ had: 0, unreadable: 2 })).desc).toBe('已添加 345 个，2 个无法读取，已跳过。再次导入时仅添加新增的项目');
    expect(importedLine(state({ phase: 'failed', message: '找不到所选文件' }))).toMatchObject({
      tone: 'error', desc: '找不到所选文件。重新选择同一文件将从中断处继续',
    });
  });

  it('说明书：还剩几个；暂停、停着等各写什么，等到几点写几点（防：半天不动，以为坏了）', () => {
    expect(readmesLine(state(), now)).toBeNull();
    expect(readmesLine(state({ left: 118 }), now)?.label).toBe('正在下载说明书，还剩 118 个');
    expect(readmesLine(state({ left: 118, paused: true, held: '无法连接 GitHub' }), now)?.label).toBe('说明书下载已暂停，还剩 118 个');
    const held = { left: 118, held: 'GitHub 限制了访问频率', until: new Date(2026, 11, 24, 11, 20) };
    expect(readmesLine(state(held), now)?.desc).toBe('GitHub 限制了访问频率，11:20 自动继续');
    expect(readmesLine(state({ ...held, until: null }), now)?.desc).toBe('GitHub 限制了访问频率，稍后自动继续');
  });

  it('动手前说的数：开了「包含已归档的项目」一起算；已有的、读不懂的没有就不写；新建的分类最多列四个', () => {
    const look: HiGitHubLook = {
      path: '/a.json', exportedAt: null, active: { total: 357, had: 12, intros: 355, covers: 340 }, archived: { total: 8, had: 1, intros: 8, covers: 2 },
      matched: 11, fresh: ['一', '二', '三', '四', '五', '六'], unreadable: 1,
    };
    expect(lookFacts(look, false)).toEqual({
      rows: [['新增', '345 个项目'], ['已有', '12 个，仅补充缺少的内容'], ['中文介绍', '355 个'], ['封面', '340 张'], ['无法读取', '1 个，将跳过'],
        ['分类', '11 个已有，6 个新建']],
      list: [['一', '新建'], ['二', '新建'], ['三', '新建'], ['四', '新建']], more: '另有 2 个',
    });
    expect(lookFacts(look, true).rows.slice(0, 4)).toEqual([['新增', '352 个项目'], ['已有', '13 个，仅补充缺少的内容'], ['中文介绍', '363 个'], ['封面', '342 张']]);
    const fresh = lookFacts({ ...look, active: { ...look.active, had: 0 }, matched: 0, fresh: [], unreadable: 0 }, false);
    expect(fresh.rows.map(([name]) => name)).toEqual(['新增', '中文介绍', '封面', '分类']);
    expect(fresh.rows.at(-1)).toEqual(['分类', '无']);
  });
});

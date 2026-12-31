import { describe, expect, it } from 'vitest';
import type { ProjectIntros } from '../../bridge';
import { costText, introLines } from './introsState';

const now = new Date(2026, 11, 24, 11, 0);
const none: ProjectIntros = { missing: 0, waiting: 0, filling: 0, failed: 0, stopped: null, held: null, until: null };
const state = (change: Partial<ProjectIntros>): ProjectIntros => ({ ...none, ...change });
const lines = (change: Partial<ProjectIntros>, subscribed = false) =>
  introLines(state(change), subscribed, now).map(({ label, desc, action }) => [label, desc, action]);

describe('「GitHub 项目介绍」下面那几行', () => {
  it('没有要说的一行都不出', () => {
    expect(lines({})).toEqual([]);
  });

  it('以前存的先说几个、大概多少钱，点了才写（防：选个模型就花掉一笔钱）', () => {
    expect(lines({ missing: 357 })).toEqual([['357 个项目没有中文介绍', '接口费用约 12 元，按低价模型估算，以实际账单为准', 'fill']]);
    expect(costText(12, false)).toBe('接口费用不到 1 元，按低价模型估算，以实际账单为准');
    expect(costText(357, true)).toBe('使用订阅中的额度，不另行收费');
  });

  it('在写：补写的能停，新收的写着不用管', () => {
    expect(lines({ waiting: 300, filling: 299 })).toEqual([['正在生成中文介绍，还剩 300 个', '逐个生成，期间可正常使用', 'stop']]);
    expect(lines({ waiting: 1 })).toEqual([['正在生成中文介绍，还剩 1 个', '逐个生成，期间可正常使用', null]]);
  });

  it('自己会好的写几点接着，不红；要用户去改的红字写原因、能重试；没写成的另起一行', () => {
    const until = new Date(2026, 11, 24, 11, 20);
    expect(lines({ waiting: 2, held: '模型繁忙，稍后自动继续', until })).toEqual([['中文介绍等待生成，还剩 2 个', '模型繁忙，11:20 自动继续', null]]);
    expect(lines({ waiting: 2, held: '无法连接模型，恢复后自动继续', until })[0]![1]).toBe('无法连接模型，11:20 重试');
    expect(lines({ waiting: 2, held: '模型繁忙，稍后自动继续' })[0]![1]).toBe('模型繁忙，稍后自动继续');
    const stopped = introLines(state({ waiting: 2, stopped: '密钥不对', failed: 3 }), false, now);
    expect(stopped.map(({ label, desc, tone, action }) => [label, desc, tone, action])).toEqual([['中文介绍已停止生成，还剩 2 个', '密钥不对', 'error', 'retry']]);
    expect(lines({ waiting: 2, stopped: '密钥不对', until })[0]![1]).toBe('密钥不对（11:20 自动重试）');
    expect(lines({ failed: 3, missing: 5 }).map(([label, , action]) => [label, action]))
      .toEqual([['3 个项目未能生成中文介绍', 'retry'], ['5 个项目没有中文介绍', 'fill']]);
  });
});

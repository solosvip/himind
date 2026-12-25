import { describe, expect, it } from 'vitest';
import type { ReworkRun } from '../../bridge';
import { planText, reworkLine } from './reworkState';

const now = new Date(2026, 11, 24, 11, 0);
const run = (change: Partial<ReworkRun>): ReworkRun =>
  ({ mode: 'all', phase: 'running', total: 357, target: 357, done: 45, problem: null, held: null, until: null, failed: [], ...change });
const line = (change: Partial<ReworkRun>) => {
  const { label, desc, mark, buttons } = reworkLine(run(change), now);
  return [label, desc, mark, buttons.map((one) => one.name).join(' ')];
};
const lost = (count: number) => Array.from({ length: count }, (_, id) => ({ id, name: `lamp-${id}`, problem: '' }));

describe('设置「GitHub」的「重新整理」', () => {
  it('开始以前写清先整理几个、全部整理完大概多少钱（防：以为点一下只花一点，其实几百个都要钱）', () => {
    const fee = '按低价模型估算，以实际账单为准';
    expect(planText('all', 357, false)).toBe(`先整理 20 个样本供查看，共 357 个项目；接口费用约 12 元，${fee}`);
    expect(planText('tags', 357, false)).toBe(`介绍保持不变，先整理 20 个样本供查看，共 357 个项目；接口费用约 2 元，${fee}`);
    expect(planText('all', 20, true)).toBe('共 20 个项目，整理后可先查看再替换；使用订阅中的额度，不另行收费');
    expect(planText('all', 0, false)).toBe('没有已生成中文介绍的项目');
  });

  it('在整理：写几分之几，能暂停；停着的能继续、能结束；出了毛病的红字写为什么', () => {
    expect(line({ phase: 'sampling', target: 20, done: 3 })).toEqual(['正在整理样本 3/20', '完成后可对比新旧内容，确认前不会更改项目', 'progress', '暂停']);
    expect(line({})).toEqual(['正在重新整理 45/357', '逐个整理并替换，期间可正常使用', 'progress', '暂停']);
    const until = new Date(2026, 11, 24, 11, 20);
    expect(line({ held: '模型繁忙，稍后自动继续', until })).toEqual(['重新整理等待继续，已完成 45/357', '模型繁忙，11:20 自动继续', 'attention', '暂停']);
    expect(line({ phase: 'paused' })).toEqual(['重新整理已暂停，已完成 45/357', '可随时继续，已整理的不会重复整理', 'attention', '结束 继续']);
    expect(line({ phase: 'paused', problem: '密钥不对' })).toEqual(['重新整理已暂停，已完成 45/357', '密钥不对', 'failed', '结束 继续']);
    expect(reworkLine(run({ phase: 'paused', problem: '密钥不对' }), now).tone).toBe('error');
  });

  it('样本好了去看；整理完了写换了几个，没整理成的不算；一个都没成的不说「已整理」', () => {
    const sampled = { phase: 'sampled', target: 20, done: 20 } as const;
    expect(line({ ...sampled, failed: lost(2) })).toEqual(['18 个样本已整理完成', '项目尚未更改，查看后再决定是否替换', 'attention', '查看样本']);
    expect(line({ ...sampled, failed: lost(20) })).toEqual(['样本均未能整理', '项目保持原有内容', 'attention', '结束']);
    expect(line({ phase: 'done', done: 357, failed: lost(3) })).toEqual(['已重新整理 354 个项目', '新的内容已替换到项目中', 'done', '完成']);
    expect(line({ phase: 'done', total: 2, target: 2, done: 2, failed: lost(2) })[0]).toBe('项目均未能整理');
  });
});

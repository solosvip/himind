import { describe, expect, it } from 'vitest';
import { firstWords, type FirstFacts } from './firstSteps';

/** 模型都选好了、收过东西、还没拆过 */
const READY: FirstFacts = {
  saved: 230, split: 'OpenRouter', settle: 'Claude Code', looksUp: true, direction: '长到知识树',
  entries: 0, fitting: 0, waiting: 0, trunks: [], splitting: 0, settling: 0, paused: null, failed: 0,
};
const nextOf = (facts: Partial<FirstFacts>) => {
  const { next, at } = firstWords({ ...READY, ...facts });
  return [at, next.text, next.button, next.go];
};

describe('知识树还空着时那一页写什么', () => {
  it('一样一样来：先选模型，再拆收藏，再确认主干', () => {
    expect(nextOf({ split: null, settle: null })).toEqual([0, '选择拆解和沉淀使用的模型', '前往设置', 'models']);
    expect(nextOf({ split: null })).toEqual([0, '选择拆解使用的模型', '前往设置', 'models']);
    expect(nextOf({ settle: null })).toEqual([0, '选择沉淀使用的模型', '前往设置', 'models']);
    expect(nextOf({})).toEqual([1, '在任意一条收藏下方点「存到知识库」', '前往收藏', 'items']);
    expect(nextOf({ saved: 0 })).toEqual([1, '保存收藏后，在它下方点「存到知识库」', '前往收藏', 'items']);
    expect(nextOf({ splitting: 2 })).toEqual([1, '正在拆解 2 条收藏', '查看进度', 'progress']);
    expect(nextOf({ settling: 2, entries: 3 })).toEqual([2, '正在归入知识树 2 条', '查看进度', 'progress']);
    expect(nextOf({ waiting: 3, entries: 3 })).toEqual([2, '3 项内容等待归类', '前往待归类', 'waiting']);
  });

  it('等着用户点头的排在没选模型前面（防：拆好了在等，页面还叫人去设置）；停住的、正在做的排在最前面', () => {
    expect(nextOf({ settle: null, waiting: 3, entries: 3 })[3]).toBe('waiting');
    expect(nextOf({ waiting: 3, entries: 3, splitting: 1 })[1]).toBe('正在拆解 1 条收藏');
    expect(nextOf({ waiting: 3, splitting: 1, paused: '模型余额不足' })).toEqual([1, '模型余额不足', '查看进度', 'progress']);
    expect(nextOf({ settling: 1, paused: '模型余额不足' })[0]).toBe(2);
  });

  it('没成的、拆出来的都不归入知识树的，说清楚该怎么办（防：拆了好几条，树一直空着，不知道为什么）', () => {
    expect(nextOf({ failed: 2, entries: 1 })).toEqual([1, '2 条收藏处理失败', '查看进度', 'progress']);
    expect(nextOf({ entries: 4 })).toEqual([1, '拆解时选中「长到知识树」，才会归入知识树', '前往收藏', 'items']);
    // 归上去过、又全撤回了的
    expect(nextOf({ entries: 4, fitting: 1 })[1]).toBe('在任意一条收藏下方点「存到知识库」');
    expect(nextOf({ direction: null })).toEqual([1, '没有开启会归入知识树的拆解方向', '前往设置', 'directions']);
  });

  it('三步后面的灰字：做完的写做成了什么，没轮到的写要做什么，正轮到的不写（底下的框里写着）', () => {
    const notes = (facts: Partial<FirstFacts>) => firstWords({ ...READY, ...facts }).steps.map((step) => `${step.done ? '✓' : ''}${step.note}`);
    expect(notes({ split: null, settle: null })).toEqual(['', '在收藏下方点「存到知识库」', 'AI 提出，由你确认']);
    expect(notes({})).toEqual(['✓OpenRouter、Claude Code', '', 'AI 提出，由你确认']);
    expect(notes({ split: 'Claude Code', waiting: 3, entries: 4 })).toEqual(['✓Claude Code', '✓已拆出 4 条内容', '']);
    // 主干点过头、正在归：第三步算做完（防：左栏都长出这根主干了，这里还空着）
    expect(notes({ split: 'Claude Code', entries: 4, trunks: ['阳台种花'], settling: 1 })).toEqual(['✓Claude Code', '✓已拆出 4 条内容', '✓阳台种花']);
  });

  it('会把什么发给谁：拆解一行、沉淀一行，写真的那一个；能上网查证的只有 Claude Code，别的说清楚', () => {
    expect(firstWords(READY).sends).toEqual([
      '拆解时将标题、正文、文字稿、图片中的文字发送给 OpenRouter',
      '沉淀时将拆出的内容发送给 Claude Code，并上网查证',
    ]);
    expect(firstWords({ ...READY, split: null, settle: '阿里云百炼', looksUp: false }).sends).toEqual([
      '拆解时将标题、正文、文字稿、图片中的文字发送给所选模型',
      '沉淀时将拆出的内容发送给阿里云百炼，仅 Claude Code 能上网查证',
    ]);
  });

  it('没问到选了哪个（后台断着）：不当成没选，也不写错名字', () => {
    const words = firstWords({ ...READY, split: undefined, settle: undefined, looksUp: false });
    expect(words.next.go).toBe('items');
    expect(words.steps[0]).toMatchObject({ done: false, note: '拆解和沉淀各选一个' });
    expect(words.sends[0]).toContain('发送给所选模型');
  });
});

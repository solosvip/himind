import { describe, expect, it } from 'vitest';
import { firstWords, type FirstFacts } from './firstSteps';

/** 助手的模型选好了、收过东西、还没整理过 */
const READY: FirstFacts = { saved: 230, model: 'Claude Code', waiting: 0, trunks: [], splitting: 0, settling: 0, paused: null, failed: 0 };
const nextOf = (facts: Partial<FirstFacts>) => {
  const { next, at } = firstWords({ ...READY, ...facts });
  return [at, next.text, next.button, next.go];
};

describe('知识树还空着时那一页写什么', () => {
  it('先选助手的模型，再去收藏里点「存到知识库」', () => {
    expect(nextOf({ model: null })).toEqual([0, '选择助手使用的模型', '前往设置', 'models']);
    expect(nextOf({})).toEqual([1, '在任意一条收藏下方点「存到知识库」', '前往收藏', 'items']);
    expect(nextOf({ saved: 0 })).toEqual([1, '保存收藏后，在它下方点「存到知识库」', '前往收藏', 'items']);
  });

  it('其他 AI 拆进来的：正在拆、正在归、等归类、没成的照样说（防：在动、在等，页面却叫人从头开始）', () => {
    expect(nextOf({ splitting: 2 })).toEqual([1, '正在拆解 2 条收藏', '查看进度', 'progress']);
    expect(nextOf({ settling: 2 })).toEqual([2, '正在归入知识树 2 条', '查看进度', 'progress']);
    expect(nextOf({ waiting: 3, model: null })).toEqual([2, '3 项内容等待归类', '前往待归类', 'waiting']);
    expect(nextOf({ failed: 2 })).toEqual([1, '2 条收藏处理失败', '查看进度', 'progress']);
    expect(nextOf({ waiting: 3, splitting: 1, paused: '模型余额不足' })).toEqual([1, '模型余额不足', '查看进度', 'progress']);
    expect(nextOf({ settling: 1, paused: '模型余额不足' })[0]).toBe(2);
  });

  it('三步后面的灰字：做完的写做成了什么，没轮到的写要做什么，正轮到的不写（底下的框里写着）', () => {
    const notes = (facts: Partial<FirstFacts>) => firstWords({ ...READY, ...facts }).steps.map((step) => `${step.done ? '✓' : ''}${step.note}`);
    expect(notes({ model: null })).toEqual(['', '在收藏下方点「存到知识库」', '助手先给出建议，确认后写成主题']);
    expect(notes({})).toEqual(['✓Claude Code', '', '助手先给出建议，确认后写成主题']);
    expect(notes({ trunks: ['阳台种花'] })).toEqual(['✓Claude Code', '', '✓阳台种花']);
  });

  it('会把什么发给谁：写真选的那一个（防：别的收藏也发了，却没说）', () => {
    expect(firstWords(READY).sends).toEqual(['整理时将这条收藏和相关收藏的文字，以及最近收藏的标题发送给 Claude Code']);
    expect(firstWords({ ...READY, model: null }).sends).toEqual(['整理时将这条收藏和相关收藏的文字，以及最近收藏的标题发送给所选模型']);
  });

  it('没问到选了哪个（后台断着）：不当成没选，也不写错名字', () => {
    const words = firstWords({ ...READY, model: undefined });
    expect(words.next.go).toBe('items');
    expect(words.steps[0]).toMatchObject({ done: false, note: '用于助手' });
    expect(words.sends[0]).toContain('发送给所选模型');
  });
});

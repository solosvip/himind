import { describe, expect, it } from 'vitest';
import { readingWords, type Reading } from './firstReading';

type Facts = Parameters<typeof readingWords>[0];
const reading = (change: Partial<Reading> = {}): Reading => ({ left: 0, read: 0, older: 0, stopped: null, ...change });
const words = (change: Partial<Facts> = {}) => readingWords({ settle: 'Claude Code', waiting: 0, trunks: [], reading: reading(), ...change });
const nextOf = (change: Partial<Facts> = {}) => {
  const { next, at } = words(change);
  return [at, next.text, next.button, next.go];
};

describe('知识树还空着、开着自动读取时那一页写什么', () => {
  it('不叫人去点「存到知识库」（防：开着自动读，页面还教人一条条点）；以前收的还没读，去设置里挑', () => {
    expect(nextOf()).toEqual([1, '新存的收藏会自动读进知识树', '前往收藏', 'items']);
    expect(nextOf({ reading: reading({ older: 230 }) })).toEqual([1, '新存的会自动读取，以前的在设置中选择', '前往设置', 'directions']);
    expect(JSON.stringify(words())).not.toContain('存到知识库');
  });

  it('没选模型、停住了、等着加主干、正读着，各说各的；等用户点头的排在正读着的前面', () => {
    expect(nextOf({ settle: null })).toEqual([0, '选择沉淀使用的模型', '前往设置', 'models']);
    expect(nextOf({ waiting: 1, reading: reading({ left: 9, stopped: '余额不足' }) })).toEqual([1, '余额不足', '前往设置', 'directions']);
    expect(nextOf({ waiting: 1, reading: reading({ left: 9 }) })).toEqual([2, '1 项内容等待归类', '前往待归类', 'waiting']);
    expect(nextOf({ reading: reading({ left: 9 }) })).toEqual([1, '正在读取 9 条收藏', '前往设置', 'directions']);
  });

  it('三步后面的灰字：做完的写做成了什么，正轮到的不写；只写发给沉淀的那一个', () => {
    const notes = (change: Partial<Facts>) => words(change).steps.map((step) => `${step.done ? '✓' : ''}${step.name}${step.note}`);
    expect(notes({ settle: null })).toEqual(['选择模型', '读取收藏保存后自动读取', '确认主干AI 提出，由你确认']);
    expect(notes({ waiting: 1, reading: reading({ read: 3 }) })).toEqual(['✓选择模型Claude Code', '✓读取收藏已读取 3 条', '确认主干']);
    expect(words().sends).toEqual(['读取时将标题、正文、文字稿、图片中的文字，和知识树中相近的内容发送给 Claude Code']);
  });
});

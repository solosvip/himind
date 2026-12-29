import { describe, expect, it } from 'vitest';
import type { Idea } from '../../bridge';
import { doneText, failText } from './ideaWords';

const was = (state: Idea['state'], url: string | null = null): Idea => ({ state, at: null, url, due: null, late: null });

describe('标完选题说的那句话', () => {
  it('换了一种说标成了什么；还是已写、只动了链接的说链接（防：改个链接说「已标为已写」）', () => {
    expect(doneText(was('unwritten'), 'written', 'https://example.com/a')).toBe('已标为「已写」');
    expect(doneText(was('written'), 'passed', '')).toBe('已标为「已过时」');
    expect(doneText(was('passed'), 'unwritten', '')).toBe('已改回「未写」');
    expect(doneText(was('written'), 'written', 'https://example.com/b')).toBe('已保存发布链接');
    expect(doneText(was('written', 'https://example.com/a'), 'written', '')).toBe('已移除发布链接');
  });
  it('没改成的写清是哪一样没成、为什么', () => {
    expect(failText(was('unwritten'), 'written', '这不是一个网址')).toBe('无法标为「已写」：这不是一个网址');
    expect(failText(was('written'), 'written', '这不是一个网址')).toBe('无法保存发布链接：这不是一个网址');
  });
});

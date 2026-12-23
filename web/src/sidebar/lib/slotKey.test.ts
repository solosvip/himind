// ⌘1–9 按侧栏从上到下切：认哪几个键
import { describe, expect, it } from 'vitest';
import { slotFor } from './slotKey';

const key = (code: string, mods: Partial<Record<'metaKey' | 'altKey' | 'shiftKey' | 'ctrlKey', boolean>> = {}) => ({ code, metaKey: false, altKey: false, shiftKey: false, ctrlKey: false, ...mods });

describe('⌘1–9', () => {
  it('⌘1 到 ⌘9 各是第几个（认键的位置，中文输入法下也认）', () => {
    expect(slotFor(key('Digit1', { metaKey: true }))).toBe(1);
    expect(slotFor(key('Digit9', { metaKey: true }))).toBe(9);
  });

  it('⌘0、小键盘、不按 ⌘、多按了别的修饰键都不算（⇧⌘1、⌥⌘1、⌃⌘1 留给别的事）', () => {
    expect(slotFor(key('Digit0', { metaKey: true }))).toBeNull();
    expect(slotFor(key('Numpad1', { metaKey: true }))).toBeNull();
    expect(slotFor(key('Digit1'))).toBeNull();
    expect(slotFor(key('Digit1', { metaKey: true, shiftKey: true }))).toBeNull();
    expect(slotFor(key('Digit1', { metaKey: true, altKey: true }))).toBeNull();
    expect(slotFor(key('Digit1', { metaKey: true, ctrlKey: true }))).toBeNull();
  });
});

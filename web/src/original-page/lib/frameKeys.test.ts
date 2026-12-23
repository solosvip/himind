import { describe, expect, it } from 'vitest';
import { comboOf } from '../../shortcuts';
import { forwards, frameCombo, type KeyFacts } from './frameKeys';

const press = (code: string, mods: Partial<Record<'ctrlKey' | 'altKey' | 'shiftKey' | 'metaKey', boolean>> = {}) => ({
  code, ctrlKey: false, altKey: false, shiftKey: false, metaKey: false, ...mods,
});

describe('原版框里按的键写成一组（照键表的写法）', () => {
  it('和键表认的一模一样（防：框里写成另一种写法，窗口给的键一个都对不上，按了没反应）', () => {
    const samples = [
      press('KeyJ'), press('Space'), press('Enter'), press('NumpadEnter'), press('Escape'), press('ArrowDown'),
      press('KeyC', { metaKey: true }), press('Backspace', { metaKey: true }), press('Delete', { metaKey: true }),
      press('Slash', { shiftKey: true }), press('KeyS', { altKey: true, metaKey: true }), press('KeyA', { ctrlKey: true, shiftKey: true }),
      press('Digit1', { metaKey: true }), press('Comma', { altKey: true, metaKey: true }), press('ArrowRight'),
    ];
    for (const one of samples) expect(frameCombo(one)).toBe(comboOf(one));
  });
});

describe('原版框里按的键交不交给窗口', () => {
  const wanted = new Set(['KeyJ', 'Space', 'Enter', 'Escape', 'cmd+KeyC', 'cmd+Backspace']);
  const facts = (combo: string, more: Partial<KeyFacts> = {}): KeyFacts => ({
    combo, composing: false, typing: false, pressable: false, textSelected: false, ...more,
  });

  it('窗口要的键交出去（防：在原版里点了一下，J、空格、Esc、⌘⌫ 都没反应，得先点框外面）', () => {
    for (const combo of wanted) expect(forwards(facts(combo), wanted)).toBe(true);
  });

  it('窗口没要的键留在框里：菜单栏的 ⌘K、⌘[ 由菜单栏接，⌘Q、⌘W、Tab 照系统的（防：交出去以后做两遍，或者退不出 himind）', () => {
    for (const combo of ['cmd+KeyK', 'cmd+BracketLeft', 'cmd+KeyQ', 'cmd+KeyW', 'Tab', 'KeyX']) expect(forwards(facts(combo), wanted)).toBe(false);
  });

  it('原版里选着字时 ⌘C 是拷贝那段字，不是复制路径（防：想拷一句话，拷走的是文件路径）', () => {
    expect(forwards(facts('cmd+KeyC', { textSelected: true }), wanted)).toBe(false);
    expect(forwards(facts('cmd+KeyC'), wanted)).toBe(true);
    expect(forwards(facts('KeyJ', { textSelected: true }), wanted)).toBe(true);
  });

  it('输入法正在拼字、焦点在能打字的地方都不交（防：拼字时按的空格、回车换了一篇）', () => {
    expect(forwards(facts('Space', { composing: true }), wanted)).toBe(false);
    expect(forwards(facts('KeyJ', { typing: true }), wanted)).toBe(false);
  });

  it('焦点在原版的链接上：空格、回车归链接，别的键照交（防：回车本来是打开链接，却换了一篇）', () => {
    expect(forwards(facts('Enter', { pressable: true }), wanted)).toBe(false);
    expect(forwards(facts('Space', { pressable: true }), wanted)).toBe(false);
    expect(forwards(facts('KeyJ', { pressable: true }), wanted)).toBe(true);
  });
});

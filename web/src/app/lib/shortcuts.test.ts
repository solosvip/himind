// 窗口的快捷键：⌥⌘S、⇧⌘↩、⌘[、⌘]，别的组合不误认
import { expect, test } from 'vitest';
import { commandFor } from './shortcuts';

const key = (code: string, _key: string, mods: { meta?: boolean; alt?: boolean; shift?: boolean; ctrl?: boolean } = {}) =>
  commandFor({ code, metaKey: mods.meta ?? true, altKey: mods.alt ?? false, shiftKey: mods.shift ?? false, ctrlKey: mods.ctrl ?? false });

test('四个快捷键各对一件事', () => {
  expect(key('KeyS', 'ß', { alt: true })).toBe('toggleSidebar');
  expect(key('Enter', 'Enter', { shift: true })).toBe('toggleFull');
  expect(key('BracketLeft', '[')).toBe('back');
  expect(key('BracketRight', ']')).toBe('forward');
});

test('中文输入法下 ⌘[ 打出来是「【」：照样是返回', () => {
  expect(key('BracketLeft', '【')).toBe('back');
  expect(key('BracketRight', '】')).toBe('forward');
});

test('别的组合不误认：⌘S、⌃⌘S、⇧⌘[（以后给别的用）、不按 ⌘ 的', () => {
  expect(key('KeyS', 's')).toBeNull();
  expect(key('KeyS', 's', { alt: true, ctrl: true })).toBeNull();
  expect(key('BracketLeft', '{', { shift: true })).toBeNull();
  expect(key('BracketLeft', '[', { meta: false })).toBeNull();
  expect(key('Enter', 'Enter')).toBeNull();
});

test('⌘, 打开设置（中文输入法下打出来是「，」也算），⌥⌘, 打开高级（待定第 37 张）；⇧⌘, 不算', () => {
  expect(key('Comma', ',')).toBe('openSettings');
  expect(key('Comma', '，')).toBe('openSettings');
  expect(key('Comma', '<', { shift: true })).toBeNull();
  expect(key('Comma', '≤', { alt: true })).toBe('openAdvanced');
  expect(key('Comma', ',', { meta: false })).toBeNull();
});

test('⌘A 全选（第 16 张）；⇧⌘A、⌥⌘A、不按 ⌘ 的 A 不算', () => {
  expect(key('KeyA', 'a')).toBe('selectAll');
  // 防：别的键盘布局下 A 打出来不是 a，⌘A 不灵
  expect(key('KeyA', 'q')).toBe('selectAll');
  expect(key('KeyA', 'A', { shift: true })).toBeNull();
  expect(key('KeyA', 'å', { alt: true })).toBeNull();
  expect(key('KeyA', 'a', { meta: false })).toBeNull();
});

test('⌘Z 撤销（第 15 张）；⇧⌘Z（重做，以后再说）、⌥⌘Z、不按 ⌘ 的 Z 不算', () => {
  expect(key('KeyZ', 'z')).toBe('undo');
  // 防：别的键盘布局下 Z 打出来不是 z，⌘Z 不灵
  expect(key('KeyZ', 'y')).toBe('undo');
  expect(key('KeyZ', 'Z', { shift: true })).toBeNull();
  expect(key('KeyZ', 'Ω', { alt: true })).toBeNull();
  expect(key('KeyZ', 'z', { meta: false })).toBeNull();
});

test('⌘J 向助手提问（助手第 05 张）；⇧⌘J、不按 ⌘ 的 J 不算', () => {
  expect(key('KeyJ', 'j')).toBe('ask');
  expect(key('KeyJ', 'J', { shift: true })).toBeNull();
  expect(key('KeyJ', 'j', { meta: false })).toBeNull();
});

test('⌘F 在此页中搜索、⇧⌘F 搜索全部内容（第 18 张）；⌥⌘F、⌃⌘F、不按 ⌘ 的 F 不算', () => {
  expect(key('KeyF', 'f')).toBe('find');
  expect(key('KeyF', 'F', { shift: true })).toBe('findAll');
  // 防：别的键盘布局下这个位置打出来不是 f（比如德沃夏克是 u），⌘F 不灵
  expect(key('KeyF', 'u')).toBe('find');
  expect(key('KeyF', 'ƒ', { alt: true })).toBeNull();
  expect(key('KeyF', 'f', { ctrl: true })).toBeNull();
  expect(key('KeyF', 'f', { meta: false })).toBeNull();
});

test('⌘K 打开 ⌘K 的框（第 19 张）；认键的位置，⇧⌘K、⌥⌘K、不按 ⌘ 的 K 不算（K 是列表里的「上一条」）', () => {
  expect(key('KeyK', 'k')).toBe('commandPalette');
  expect(key('KeyK', 't')).toBe('commandPalette');
  expect(key('KeyK', 'K', { shift: true })).toBeNull();
  expect(key('KeyK', '˚', { alt: true })).toBeNull();
  expect(key('KeyK', 'k', { meta: false })).toBeNull();
});

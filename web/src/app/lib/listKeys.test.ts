// 列表的按键：↑↓ J K 换着看，空格开关详情，↩ 打开；带修饰键的、拼字时的、焦点在输入框和按钮上的不误认。
// 焦点在什么上（focusOf）要真页面，在网页检查里按（web/checks/listKeys.sh）
import { expect, test } from 'vitest';
import { listKeyFor, type Focus } from './listKeys';

type Mods = { meta?: boolean; alt?: boolean; shift?: boolean; ctrl?: boolean; composing?: boolean; keyCode?: number };
const press = (code: string, key: string, focus: Focus = 'other', mods: Mods = {}, wall = false) =>
  listKeyFor(
    {
      code,
      key,
      metaKey: !!mods.meta,
      altKey: !!mods.alt,
      shiftKey: !!mods.shift,
      ctrlKey: !!mods.ctrl,
      isComposing: !!mods.composing,
      keyCode: mods.keyCode ?? 0,
    },
    focus,
    wall,
  );

test('← → 和 ⌘+ ⌘- ⌘0 只在图片墙上认，别的列表里留给浏览器', () => {
  const wall = (code: string, mods: Mods = {}) => press(code, code, 'other', mods, true);
  expect([wall('ArrowLeft'), wall('ArrowRight'), wall('ArrowDown')]).toEqual(['prev', 'next', 'down']);
  expect([wall('Equal', { meta: true }), wall('Equal', { meta: true, shift: true }), wall('Minus', { meta: true }), wall('Digit0', { meta: true })]).toEqual([
    'larger', 'larger', 'smaller', 'normal',
  ]);
  expect(press('ArrowLeft', 'ArrowLeft')).toBeNull();
  expect(press('Equal', '=', 'other', { meta: true })).toBeNull();
  // 滑块上的方向键归滑块
  expect(press('ArrowRight', 'ArrowRight', 'arrows', {}, true)).toBeNull();
});

test('↑↓ 和 J K 换着看，空格开关详情，↩ 打开', () => {
  expect(press('ArrowDown', 'ArrowDown')).toBe('down');
  expect(press('KeyJ', 'j')).toBe('next');
  expect(press('ArrowUp', 'ArrowUp')).toBe('up');
  expect(press('KeyK', 'k')).toBe('prev');
  expect(press('Space', ' ')).toBe('toggle');
  expect(press('Enter', 'Enter')).toBe('open');
  expect(press('KeyX', 'x')).toBeNull();
});

test('U 标已读 / 未读、S 标星（第 12 张）；⌥⌘S 是收起侧栏，不算标星；在输入框里打 s 不算', () => {
  expect(press('KeyU', 'u')).toBe('read');
  expect(press('KeyS', 's')).toBe('star');
  // 中文输入法、别的键盘布局下照键的位置认
  expect(press('KeyS', 'ß')).toBe('star');
  expect(press('KeyS', 's', 'pressable')).toBe('star');
  expect(press('KeyS', 's', 'other', { meta: true, alt: true })).toBeNull();
  expect(press('KeyS', 's', 'typing')).toBeNull();
  expect(press('KeyU', 'u', 'arrows')).toBeNull();
});

test('T 放进分类（第 13 张）；在输入框里打 t、⌘T 不算', () => {
  expect(press('KeyT', 't')).toBe('file');
  expect(press('KeyT', 't', 'typing')).toBeNull();
  expect(press('KeyT', 't', 'other', { meta: true })).toBeNull();
});

test('O 在浏览器打开原帖；在输入框里打 o 不算', () => {
  expect(press('KeyO', 'o')).toBe('original');
  // 焦点在按钮上按 O 也是打开原帖（按钮自己只认空格和 ↩）
  expect(press('KeyO', 'o', 'pressable')).toBe('original');
  expect(press('KeyO', 'o', 'typing')).toBeNull();
  expect(press('KeyO', 'o', 'other', { meta: true })).toBeNull();
});

test('别的键盘布局下 J 打出来不是 j：照键的位置认；中文输入法正在拼字时不算', () => {
  // 防：中文输入法开着时按 j 是在拼字，列表却跳了一条
  expect(press('KeyJ', 'ј')).toBe('next');
  expect(press('KeyJ', 'Process')).toBeNull();
  expect(press('KeyJ', 'j', 'other', { composing: true })).toBeNull();
  // WebKit 拼完那一下：isComposing 已经是 false，按键编号还是 229
  expect(press('Enter', 'Enter', 'other', { keyCode: 229 })).toBeNull();
});

test('带 ⌘ ⌥ ⌃ ⇧ 的不算（⇧⌘↩ 是铺满，⇧↓ 以后是连选）', () => {
  expect(press('Enter', 'Enter', 'other', { meta: true, shift: true })).toBeNull();
  expect(press('ArrowDown', 'ArrowDown', 'other', { shift: true })).toBeNull();
  expect(press('KeyJ', 'j', 'other', { alt: true })).toBeNull();
  expect(press('KeyK', 'k', 'other', { ctrl: true })).toBeNull();
});

test('焦点在输入框里都不算；在滑块、分段切换、菜单上也都留给它', () => {
  for (const focus of ['typing', 'arrows'] as const) {
    expect(press('KeyJ', 'j', focus)).toBeNull();
    expect(press('ArrowDown', 'ArrowDown', focus)).toBeNull();
    expect(press('Space', ' ', focus)).toBeNull();
    expect(press('Enter', 'Enter', focus)).toBeNull();
  }
});

test('焦点在按钮、开关上：空格和 ↩ 留给它，↑↓ 照样换着看', () => {
  // 防：用 Tab 挪到「关闭」上按空格，详情没关、反而被列表抢去开关
  expect(press('Space', ' ', 'pressable')).toBeNull();
  expect(press('Enter', 'Enter', 'pressable')).toBeNull();
  expect(press('ArrowDown', 'ArrowDown', 'pressable')).toBe('down');
  expect(press('KeyK', 'k', 'pressable')).toBe('prev');
});

test('⌘⌫ 移到废纸篓（第 15 张）；只按 ⌫、⌥⌘⌫ 不算；在输入框里是删到行首，不算', () => {
  expect(press('Backspace', 'Backspace', 'other', { meta: true })).toBe('trash');
  expect(press('Delete', 'Delete', 'pressable', { meta: true })).toBe('trash');
  // 防：在列表里按一下 ⌫ 就扔掉一条
  expect(press('Backspace', 'Backspace')).toBeNull();
  expect(press('Backspace', 'Backspace', 'other', { meta: true, alt: true })).toBeNull();
  // 防：在搜索框里 ⌘⌫ 删字时把选着的那条扔了
  expect(press('Backspace', 'Backspace', 'typing', { meta: true })).toBeNull();
});

test('⌘C 复制路径给 AI（第 17 张）；只按 C、⇧⌘C 不算；在输入框里是拷贝打的字，不算', () => {
  expect(press('KeyC', 'c', 'other', { meta: true })).toBe('copy');
  expect(press('KeyC', 'c', 'pressable', { meta: true })).toBe('copy');
  // 防：中文输入法下 key 不是 c，⌘C 不灵（认的是键的位置）
  expect(press('KeyC', 'ç', 'other', { meta: true })).toBe('copy');
  expect(press('KeyC', 'c')).toBeNull();
  expect(press('KeyC', 'c', 'other', { meta: true, shift: true })).toBeNull();
  // 防：在搜索框里 ⌘C 拷贝打的字时，剪贴板被换成了路径
  expect(press('KeyC', 'c', 'typing', { meta: true })).toBeNull();
});

test('放着的视频（详情里）：空格停放、↑↓ 音量归它；J K 换条、S 标星照旧（待定第 26 张）', () => {
  expect(press('Space', ' ', 'player')).toBeNull();
  expect(press('ArrowUp', 'ArrowUp', 'player')).toBeNull();
  expect(press('ArrowDown', 'ArrowDown', 'player')).toBeNull();
  expect(press('KeyJ', 'j', 'player')).toBe('next');
  expect(press('KeyS', 's', 'player')).toBe('star');
});

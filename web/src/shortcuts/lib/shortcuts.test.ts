// 键表：没有两个操作用同一个键、每个操作都有说明；界面上写的键都从键表读，没有写死的
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { actionById, ACTIONS, actionsIn, ADVANCED_KEY, GROUPS } from './actions';
import { comboOf, heldKeys, isCombo, keysOf, textOf } from './combo';
import { changesOf, DEFAULTS, keymapOf, listActionIn, menuKeys, pageOnlyKeys, textIn, windowActionIn, withKey } from './keymap';
import { refusal, takenBy } from './rules';

const press = (code: string, mods: { meta?: boolean; alt?: boolean; shift?: boolean; ctrl?: boolean } = {}) =>
  comboOf({ code, metaKey: !!mods.meta, altKey: !!mods.alt, shiftKey: !!mods.shift, ctrlKey: !!mods.ctrl });

test('没有两个操作用同一个键；每个操作都有说明、归在一组里；编号不重', () => {
  const combos = [...ACTIONS.map((one) => one.combo), ADVANCED_KEY];
  expect(new Set(combos).size).toBe(combos.length);
  expect(new Set(ACTIONS.map((one) => one.id)).size).toBe(ACTIONS.length);
  expect(new Set(ACTIONS.map((one) => one.name)).size).toBe(ACTIONS.length);
  for (const one of ACTIONS) {
    expect(one.name.length).toBeGreaterThan(1);
    expect(GROUPS).toContain(one.group);
  }
});

test('打字时也认的（菜单栏里的那些）都带 ⌘ 或 ⌃', () => {
  // 防：在搜索框里打一个字母，窗口跟着动
  for (const one of ACTIONS.filter((one) => one.scope === 'window')) expect(one.combo).toMatch(/(^|\+)(cmd|ctrl)\+/);
});

test('按下的是哪一组键：修饰键照 ⌃⌥⇧⌘ 的先后；认键的位置；小键盘回车、向前删当成同一颗', () => {
  expect(press('KeyS', { meta: true, alt: true })).toBe('alt+cmd+KeyS');
  expect(press('KeyG', { meta: true, alt: true, shift: true, ctrl: true })).toBe('ctrl+alt+shift+cmd+KeyG');
  expect(press('NumpadEnter')).toBe('Enter');
  expect(press('Delete', { meta: true })).toBe('cmd+Backspace');
  // 只按着修饰键、认不出来的键（媒体键、输入法的键）不算
  expect(press('MetaLeft', { meta: true })).toBeNull();
  expect(press('MediaPlayPause')).toBeNull();
  expect(press('')).toBeNull();
});

test('写出来的样子：照苹果的写法', () => {
  expect(textOf('alt+cmd+KeyS')).toBe('⌥⌘S');
  expect(textOf('shift+cmd+Enter')).toBe('⇧⌘↩');
  expect(textOf('cmd+Comma')).toBe('⌘,');
  expect(textOf('cmd+Backspace')).toBe('⌘⌫');
  expect(textOf('Space')).toBe('空格');
  expect(keysOf('ctrl+cmd+ArrowUp')).toEqual(['⌃', '⌘', '↑']);
  expect(keysOf('F5')).toEqual(['F5']);
  expect(textIn(DEFAULTS, 'findAll')).toBe('⇧⌘F');
  expect(textOf('shift+Slash')).toBe('?');
});

test('照键找操作：列表的和窗口的分开认', () => {
  expect(listActionIn(DEFAULTS, 'KeyS')).toBe('star');
  expect(windowActionIn(DEFAULTS, 'KeyS')).toBeNull();
  expect(windowActionIn(DEFAULTS, 'cmd+KeyK')).toBe('commandPalette');
  expect(listActionIn(DEFAULTS, 'cmd+KeyK')).toBeNull();
});

test('默认的键自己都过得了「能不能用」那一关；菜单那几项和外框约好的样例一样', () => {
  for (const one of ACTIONS) expect(refusal(one, one.combo)).toBeNull();
  // 防：两边各写一份，改了一边菜单栏写的键就不对了（外框的 WindowCommands.defaults 也照这份样例核对）
  expect(menuKeys(DEFAULTS)).toEqual(samples.webToShell.menu.keys);
});

test('换键：原来用着的操作没有快捷键了；只有改过的交给后台；读回来一样', () => {
  const map = withKey(DEFAULTS, 'star', 'cmd+KeyF');
  expect(map.star).toBe('cmd+KeyF');
  expect(map.find).toBeNull();
  expect(listActionIn(map, 'KeyS')).toBeNull();
  expect(listActionIn(map, 'cmd+KeyF')).toBe('star');
  expect(windowActionIn(map, 'cmd+KeyF')).toBeNull();
  expect(textIn(map, 'find')).toBeUndefined();
  expect(menuKeys(map).find).toBe('');
  expect(changesOf(map)).toEqual({ star: 'cmd+KeyF', find: '' });
  expect(keymapOf(changesOf(map))).toEqual(map);
  expect(changesOf(DEFAULTS)).toEqual({});
});

test('后台记着的读不懂、不许用、两个撞了：当没改过，一个键始终只归一个操作', () => {
  // 防：备份里带着以后版本的写法，恢复过来整份快捷键都坏了
  expect(keymapOf({ star: 'hyper+KeyG', later: 'KeyG', read: 'cmd+KeyQ', undo: 'KeyZ' })).toEqual(DEFAULTS);
  const clash = keymapOf({ star: 'KeyG', read: 'KeyG' });
  expect([clash.star, clash.read]).toEqual(['KeyG', 'KeyU']);
  // 只记了「标星改成 U」、没记「已读没有快捷键」：U 归标星
  expect(keymapOf({ star: 'KeyU' }).read).toBeNull();
  const combos = Object.values(clash).filter((combo) => combo !== null);
  expect(new Set(combos).size).toBe(combos.length);
});

test('不许用的：系统占着的、himind 固定的；搜索、窗口、全选、撤销要带 ⌘ 或 ⌃', () => {
  const star = actionById('star');
  expect(refusal(star, 'cmd+KeyQ')).toBe('⌘Q 已被系统占用');
  expect(refusal(star, 'cmd+KeyW')).toBe('⌘W 已被系统占用');
  expect(refusal(star, 'cmd+Digit1')).toBe('⌘1 已固定用于「切换侧栏」');
  expect(refusal(star, 'ArrowUp')).toBe('↑ 已固定用于「上一条」');
  expect(refusal(star, ADVANCED_KEY)).toBe('⌥⌘, 已固定用于「高级设置」');
  // ⌘O 是菜单栏「文件 › 添加文件」自己接的：不能拿给别的操作，焦点在原版的框里时也不用网页交回来
  expect(refusal(star, 'cmd+KeyO')).toBe('⌘O 已固定用于「添加文件」');
  expect(pageOnlyKeys(DEFAULTS)).not.toContain('cmd+KeyO');
  expect(refusal(star, 'alt+shift+KeyG')).toBeNull();
  // 防：把搜索设成 G，在搜索框里打 g 就又开一回搜索
  expect(refusal(actionById('find'), 'KeyG')).toBe('此操作的快捷键需包含 ⌘ 或 ⌃');
  expect(refusal(actionById('find'), 'ctrl+KeyG')).toBeNull();
});

test('撞了谁；知识库藏着时不算「存到知识库」，列不出来的没法说撞了它', () => {
  expect(takenBy(DEFAULTS, 'star', 'cmd+KeyF', true)?.name).toBe('在此页中搜索');
  expect(takenBy(DEFAULTS, 'star', 'KeyS', true)).toBeNull();
  expect(takenBy(DEFAULTS, 'star', 'KeyL', true)?.name).toBe('存到知识库');
  expect(takenBy(DEFAULTS, 'star', 'KeyL', false)).toBeNull();
  expect(actionsIn(false).some((one) => one.id === 'kb')).toBe(false);
});

test('按住的修饰键：松开的那一颗不算', () => {
  const event = { type: 'keydown', key: 'Alt', code: 'AltLeft', metaKey: true, altKey: true, shiftKey: false, ctrlKey: false };
  expect(heldKeys(event)).toEqual(['⌥', '⌘']);
  // 防：松开 ⌘ 的那一下还记着 ⌘ 按着，格子里一直留着「⌘」
  expect(heldKeys({ ...event, type: 'keyup', key: 'Meta', code: 'MetaLeft' })).toEqual(['⌥']);
});

test('存着的一串字是不是一组键', () => {
  for (const good of ['KeyS', 'cmd+KeyS', 'ctrl+alt+shift+cmd+F5', 'Space']) expect(isCombo(good)).toBe(true);
  for (const bad of ['', 'cmd', 'cmd+alt+KeyS', 'cmd+cmd+KeyS', 'Cmd+KeyS', 'cmd+', 'cmd+NumpadEnter', 'cmd+Foo']) expect(isCombo(bad)).toBe(false);
});

test('界面上写的键都从键表读，没有写死的', () => {
  // 防：改了键，悬停小条、菜单、⌘K 里还写着旧的
  const sources = import.meta.glob<string>(['/src/**/*.{ts,tsx}', '!/src/**/*.test.*', '!/src/design-spec/**', '!/src/**/fake/**'], { query: '?raw', import: 'default', eager: true });
  expect(Object.keys(sources).length).toBeGreaterThan(300);
  // 固定的键（Esc、← →、⌘ 点选）、设计规范页的样子、不是按键的（导出图片那几种格式的说明）照写
  const fixed = /^(Esc|←|→|⌘ 点选|体积小|兼容性好|不转换)$/;
  const found = Object.entries(sources).flatMap(([file, text]) =>
    [...text.matchAll(/(?:shortcut|data-tip-key)(?:=|: )["']([^"']+)["']/g)].filter((hit) => !fixed.test(hit[1]!)).map((hit) => `${file} ${hit[1]}`),
  );
  expect(found).toEqual([]);
});

test('窗口里的网页自己接的键：列表、详情的操作照现在的键，加固定的 ↑↓ ← →、Esc、⌘1–9、高级设置；菜单栏接的、切焦点删字的不算（公众号原版的框照它把键交回窗口）', () => {
  const now = pageOnlyKeys(DEFAULTS);
  const own = ['KeyJ', 'KeyK', 'Space', 'Enter', 'KeyS', 'cmd+KeyC', 'cmd+Backspace', 'shift+Slash', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight',
    'Escape', 'cmd+Digit1', 'cmd+Digit9', ADVANCED_KEY];
  for (const combo of own) expect(now, combo).toContain(combo);
  const notOwn = ['cmd+KeyK', 'cmd+KeyA', 'cmd+KeyZ', 'cmd+BracketLeft', 'cmd+Comma', 'Tab', 'shift+Tab', 'Backspace'];
  for (const combo of notOwn) expect(now, combo).not.toContain(combo);
  for (const combo of Object.values(menuKeys(DEFAULTS)).filter(Boolean)) expect(now, `菜单栏接的 ${combo}`).not.toContain(combo);
  const changed = pageOnlyKeys(withKey(DEFAULTS, 'star', 'KeyG'));
  expect(changed).toContain('KeyG');
  expect(changed).not.toContain('KeyS');
  expect(pageOnlyKeys(keymapOf({ star: '' }))).not.toContain('KeyS');
});

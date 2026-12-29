import { expect, test, vi } from 'vitest';
import type { Prompt, PromptCategory, PromptMedium } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { inFace } from '../../prompts';
import { bundleMenu, homeIn, promptMenu, type BundleMenuRun, type PromptMenuRun } from './promptMenu';

const category = (id: number, kind: PromptCategory['kind'], name: string, rest = false): PromptCategory => ({ id, kind, name, rest, own: false });
const categories = [
  category(1, 'image', '食物'), category(2, 'image', '产品'), category(9, 'image', '其他', true),
  category(12, 'video', '产品'), category(19, 'video', '其他', true), category(29, 'text', '其他', true),
];
const medium = (role: PromptMedium['role']): PromptMedium => ({
  role, sheet: false, url: `https://example.com/${role}`, src: 'a', width: 4, height: 3, seconds: null, small: null, frames: [],
});
const prompt = (over: Partial<Prompt> = {}): Prompt => ({
  id: 7, kind: 'image', category: 2, filed: false, title: '窗台上的纸船', line: null, text: '', foreign: false, chinese: null, translation: null, model: null,
  references: 0, slots: [], segments: [], media: [medium('image')], item: 70, source: 'x', author: '', handle: null, url: 'https://example.com/7',
  published: null, saved: new Date(0), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});
const RUNS = ['copy', 'face', 'star', 'rename', 'move', 'moveToNew', 'swap', 'origin', 'reveal', 'again', 'remove', 'putBack', 'turn'];
const runs = () => Object.fromEntries(RUNS.map((name) => [name, vi.fn()])) as unknown as PromptMenuRun & BundleMenuRun;

type Item = Extract<MenuEntry, { kind?: 'item' }>;
/** 一项一个字串：右边的短字写在箭头后面，点不了的写「灰」，分隔线是「—」 */
const told = (entries: readonly MenuEntry[]) =>
  (entries as readonly Item[]).map(({ label, value, disabled }) => (label ? label + (value ? `→${value}` : '') + (disabled ? '（灰）' : '') : '—'));
const of = (over?: Partial<Prompt>, run = runs()) => promptMenu(prompt(over), categories, false, run);
const find = (entries: readonly MenuEntry[], label: string) => (entries as readonly Item[]).find((one) => one.label === label)!;
const called = (one: () => void) => vi.mocked(one).mock.calls.length;

test('平时这几项，照这个先后；删除在最后、标成危险的', () => {
  expect(told(of())).toEqual(['复制提示词', '标星', '—', '重命名', '移到', '更换图片', '—', '打开原收藏', '在访达中显示', '重新整理', '—', '移到废纸篓']);
  expect(told(of({ starred: true }))[1]).toBe('取消标星');
  expect(find(of(), '移到废纸篓').danger).toBe(true);
});

test('原收藏彻底删了的：有网址的打开原网页，没网址的点不了；都不能重新整理（防：点了没反应，或者报一句错）', () => {
  expect(told(of({ item: null })).slice(5, 10)).toEqual(['更换图片（灰）', '—', '打开原网页', '在访达中显示', '重新整理（灰）']);
  expect(told(of({ item: null, url: 'himind-local:7' })).slice(7, 10)).toEqual(['原收藏已删除（灰）', '在访达中显示', '重新整理（灰）']);
});

test('换图那一项照墙上露着的说：更换图片、更换视频，还空着的是添加；文字那一类没有画面，不列（提示词第 13 张）', () => {
  const run = runs(), name = (kind: Prompt['kind'], ...roles: PromptMedium['role'][]) => {
    const entries = told(of({ kind, media: roles.map(medium) }, run)), at = entries.indexOf('移到');
    return entries[at + 1];
  };
  expect([name('image', 'image'), name('image', 'reference'), name('image')]).toEqual(['更换图片', '添加图片', '添加图片']);
  expect([name('video', 'video', 'cover'), name('video', 'cover'), name('video', 'image'), name('video')]).toEqual(['更换视频', '更换视频', '更换图片', '添加图片或视频']);
  expect(name('text')).toBe('—');
  find(of({}, run), '更换图片').onSelect!();
  expect(called(run.swap)).toBe(1);
});

test('废纸篓里的只能看、放回、彻底删除（防：在废纸篓里还能标星、换分类，改了也看不见）', () => {
  const run = runs(), entries = of({ trashed: new Date(1) }, run);
  expect(told(entries)).toEqual(['复制提示词', '—', '打开原收藏', '在访达中显示', '—', '从废纸篓放回', '彻底删除']);
  find(entries, '从废纸篓放回').onSelect!();
  expect([called(run.putBack), called(run.remove)]).toEqual([1, 0]);
});

test('外文的在「复制」下面能换着看；还没有中文的翻译，正翻着的点不了（防：看着中文，菜单里还写「翻译」）', () => {
  const run = runs(), chinese = { text: '窗台上的纸船', slots: [], segments: [] }, both = prompt({ text: 'A paper boat', foreign: true, chinese });
  const second = (one: Prompt, busy = false) => told(promptMenu(one, categories, busy, run))[1];
  const seen = inFace(both, { faces: new Map([[both.id, { face: 'chinese', q: '' }]]), q: '' });
  expect([second(prompt({ foreign: true })), second(prompt({ foreign: true }), true)]).toEqual(['翻译为中文', '正在翻译（灰）']);
  expect([second(both), second(seen), second(prompt())]).toEqual(['显示中文', '显示原文', '标星']);
  find(promptMenu(seen, categories, false, run), '显示原文').onSelect!();
  expect(vi.mocked(run.face).mock.calls).toEqual([['original']]);
  // 废纸篓里的：有中文的照样换着看，没有的不翻
  const trashed = new Date(1);
  expect([second({ ...both, trashed }), second(prompt({ foreign: true, trashed }))]).toEqual(['显示中文', '—']);
});

test('合集的：展开、收起，去看原收藏，整个重新整理、移到废纸篓；原收藏彻底删了的不能重新整理', () => {
  const run = runs(), made = (spread: boolean, over?: Partial<Prompt>) => bundleMenu({ key: '甲', name: '二十四节气的画', prompts: [prompt(over)] }, spread, run);
  expect(told(made(false))).toEqual(['展开合集', '—', '打开原收藏', '重新整理', '—', '移到废纸篓']);
  expect(told(made(true, { item: null, url: 'himind-local:7' }))).toEqual(['收起合集', '—', '原收藏已删除（灰）', '重新整理（灰）', '—', '移到废纸篓']);
  find(made(true), '收起合集').onSelect!();
  expect([called(run.turn), called(run.remove)]).toEqual([1, 0]);
});

test('移到：这一类的分类挑一个，新建一个，或者归到别的几类：右边写着会进哪个', () => {
  const run = runs(), places = find(of({}, run), '移到').submenu!;
  expect(told(places)).toEqual(['食物', '产品', '其他', '—', '新建分类', '—', '视频提示词→产品', '文字提示词→其他']);
  expect(told(places.filter((one) => (one as Item).checked))).toEqual(['产品']);
  find(places, '视频提示词').onSelect!();
  expect(vi.mocked(run.move).mock.calls).toEqual([[categories[3]]]);
});

test('归到另一类：有同名的分类进同名的，没有的进「其他」', () => {
  expect([homeIn('video', prompt(), categories)?.id, homeIn('text', prompt(), categories)?.id]).toEqual([12, 29]);
});

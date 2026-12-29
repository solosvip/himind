import { expect, test } from 'vitest';
import { createView, narrowed } from './view';

test('换到另一类：从头看起、展开着的收起来，搜的字留着（几类一起搜）', () => {
  const view = createView();
  view.narrow({ q: '雨夜' });
  view.set({ open: 7, at: 'recent' });
  view.go('video');
  expect(view.get()).toMatchObject({ kind: 'video', q: '雨夜', open: null, at: null, aim: null });
  // 已经在这一类：回最上面，展开着的不动
  view.set({ open: 9 });
  view.go('video');
  expect(view.get()).toMatchObject({ aim: { shelf: null }, open: 9 });
});

test('去一组：搜着、筛着的先放开，不然那一组根本没画（防：点了侧栏的分类没反应）', () => {
  const view = createView();
  view.narrow({ q: '雨夜', starred: true });
  view.go('image', 12);
  expect(view.get()).toMatchObject({ q: '', starred: false, aim: { shelf: 12 } });
  // 没在筛这一类：别的类挑着的模型留着
  view.narrow({ models: { ...view.get().models, video: 'Kling' } });
  view.go('image', 'recent');
  expect(view.get().models.video).toBe('Kling');
});

test('去一条：筛的全放开，等墙画好了展开它', () => {
  const view = createView();
  view.narrow({ models: { image: 'Seedream', video: null, web: null, text: null } });
  view.show('text', 30);
  expect(view.get()).toMatchObject({ kind: 'text', aim: { prompt: 30 }, open: null });
  expect(narrowed(view.get(), 'image')).toBe(false);
});

test('废纸篓：进去从头看、搜的筛的放开；点工具栏上的几个字在里面换类，点侧栏的一类、去一条就出来', () => {
  const view = createView();
  view.narrow({ q: '雨夜', starred: true });
  view.set({ open: 7, at: 12 });
  view.toBin('video');
  expect(view.get()).toMatchObject({ bin: true, kind: 'video', q: '', starred: false, open: null, at: null });
  view.turn('text');
  expect(view.get()).toMatchObject({ bin: true, kind: 'text' });
  // 已经在里面：再点它是回最上面
  view.set({ open: 9 });
  view.toBin('image');
  expect(view.get()).toMatchObject({ bin: true, kind: 'text', open: 9, aim: { shelf: null } });
  view.narrow({ q: '港' });
  view.go('text');
  expect(view.get()).toMatchObject({ bin: false, kind: 'text', q: '', open: null, aim: null });
  view.toBin('text');
  view.show('image', 30);
  expect(view.get()).toMatchObject({ bin: false, kind: 'image', aim: { prompt: 30 } });
});

test('模型各类挑各类的；全放开时没什么可放开的回 false（Esc 接着退别的）', () => {
  const view = createView();
  expect(view.clear()).toBe(false);
  view.narrow({ models: { image: 'Seedream', video: null, web: null, text: null } });
  expect([narrowed(view.get(), 'image'), narrowed(view.get(), 'video')]).toEqual([true, false]);
  expect([view.clear(), view.clear()]).toEqual([true, false]);
});

test('合集各开各的，后摊开的在后；在同一类里去一组照旧摊着，换一类、搜起来都收好（防：搜完回来，几百条还摊在那儿）', () => {
  const view = createView(), open = () => view.get().spread;
  for (const one of ['甲', '乙', '甲']) view.spread(one, true);
  expect(open()).toEqual(['甲', '乙']);
  view.go('image', 'recent');
  expect(open()).toEqual(['甲', '乙']);
  view.spread('甲', false);
  expect(open()).toEqual(['乙']);
  view.narrow({ q: '雨夜' });
  expect(open()).toEqual([]);
  view.spread('乙', true);
  view.turn('video');
  expect(open()).toEqual([]);
});

test('去收在合集里的一条，先摊开它的合集；去一个合集只摊开，不替人挑一条', () => {
  const view = createView();
  view.show('text', 30, '甲');
  expect(view.get()).toMatchObject({ kind: 'text', aim: { prompt: 30 }, open: null, spread: ['甲'] });
  view.toBundle('video', '乙');
  expect(view.get()).toMatchObject({ kind: 'video', aim: { bundle: '乙' }, open: null, spread: ['乙'] });
});

test('一套里正看着哪一步：换一条、收起来就回到成品（防：点开别的，标星标到了上一套的那一步）', () => {
  const view = createView();
  view.set({ open: 9 });
  view.set({ step: 3 });
  view.set({ q: '', open: 9 });
  expect(view.get().step).toBe(3);
  view.set({ open: 8 });
  expect(view.get().step).toBe(null);
});

test('外文的看哪份：一条记一份，连那会儿搜着什么；换一类、去一组都还记着', () => {
  const view = createView();
  view.look(7, 'chinese');
  view.narrow({ q: '雨夜' });
  view.look(8, 'original');
  view.go('video', 12);
  expect([...view.get().faces]).toEqual([[7, { face: 'chinese', q: '' }], [8, { face: 'original', q: '雨夜' }]]);
});

test('换上的字一条记一份；换回原样、清空了的不算换过；清除填写一起清掉', () => {
  const view = createView();
  view.fill(7, '[CITY]', '旧港');
  view.fill(7, '[COLOR]', 'red');
  view.fill(8, '[CITY]', '山城');
  view.fill(7, '[COLOR]', '[COLOR]');
  expect(view.get().fills.get(7)).toEqual({ '[CITY]': '旧港' });
  view.fill(7, '[CITY]', '  ');
  expect(view.get().fills.has(7)).toBe(false);
  view.fill(8, '[COLOR]', 'red');
  view.unfill(8);
  expect(view.get().fills.size).toBe(0);
});

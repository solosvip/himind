import { describe, expect, it } from 'vitest';
import { authorOf, authorPage, back, canGo, directoryPage, follow, forward, go, inDirectory, inSearch, kbPage, open, replace, start } from './history';
import {
  assistantPage, binPage, categoryOf, categoryPage, checkPage, editOf, editPage, editsPage, inAssistant, inBin, inCheck, inEdits, inPrompts, inTrash,
  originalPage, promptsPage, reportOf, reportPage, returnTo, searchPage, searchText, sourcePage, topicAt, type Page,
} from './history';

const all: Page = { source: 'x', path: [] };
const trash: Page = { source: 'x', path: ['废纸篓'] };
const author: Page = { source: 'x', path: ['作者', 'alice'] };

describe('前进后退', () => {
  it('一开始没有可退的、也没有可进的', () => {
    // 防：刚打开就能「返回」，退到一个不存在的页面
    const s = start(all);
    expect(canGo(s, 'back')).toBe(false);
    expect(canGo(s, 'forward')).toBe(false);
    expect(back(s)).toBeNull();
    expect(forward(s)).toBeNull();
  });

  it('换一个页面记一步，退回去再前进回来', () => {
    const s1 = go(start(all), trash, { root: true });
    expect(s1.page).toEqual(trash);
    const s2 = back(s1)!;
    expect(s2.page).toEqual(all);
    expect(canGo(s2, 'forward')).toBe(true);
    expect(forward(s2)!.page).toEqual(trash);
  });

  it('到同一个页面不记步', () => {
    // 防：再点一下已经选中的那一行，「返回」要按两下才退得动
    const s = go(start(all), { source: 'x', path: [] }, { root: true });
    expect(canGo(s, 'back')).toBe(false);
  });

  it('退回去以后去了新的页面，前面那几步就没了（和浏览器一样）', () => {
    const s = go(back(go(start(all), trash, { root: true }))!, author, {});
    expect(canGo(s, 'forward')).toBe(false);
    expect(back(s)!.page).toEqual(all);
  });

  it('同一个列表里换着看哪一条不算一步，回来时当时开着的那条也回来', () => {
    // 防：在列表里一条条看下去，返回时一条条往回退；或者退回来详情没了
    let s = open(start(all), 1);
    s = open(s, 2);
    s = go(s, author, {});
    expect(s.detail).toBeNull();
    s = back(s)!;
    expect(s.page).toEqual(all);
    expect(s.detail).toBe(2);
    s = forward(s)!;
    expect(s.page).toEqual(author);
  });

  it('从一条点到相近的另一条记一步：还在这一页，退回到点过来的那条，再前进又到那条；连着点两层一层层退', () => {
    // 防：点过去就回不来，或者按一下「返回」连页都换了
    const a = { id: 1, name: 'a' }, b = { id: 2, name: 'b' };
    let s = open(go(start(trash), all, { root: true }), 1);
    expect(s.trail).toBeNull();
    s = follow(follow(s, { from: a, to: 2 }), { from: b, to: 3 });
    expect([s.page, s.detail, s.trail?.from.name, s.fresh]).toEqual([all, 3, 'b', false]);
    s = back(s)!;
    expect([s.page, s.detail, s.trail?.from.name]).toEqual([all, 2, 'a']);
    s = back(s)!;
    expect([s.page, s.detail, s.trail]).toEqual([all, 1, null]);
    expect([forward(s)!.detail, forward(forward(s)!)!.detail, forward(forward(s)!)!.trail?.from.name]).toEqual([2, 3, 'b']);
    expect(back(s)!.page).toEqual(trash);
  });

  it('点过去以后在列表里看了别的，再退还是回到点过来的那条；去了别的页再回来，开着的还是离开时那条', () => {
    let s = follow(open(start(all), 1), { from: { id: 1, name: 'a' }, to: 2 });
    s = open(s, 9);
    expect(back(s)!.detail).toBe(1);
    s = go(s, author, {});
    expect(s.trail).toBeNull();
    s = back(s)!;
    expect([s.detail, s.trail?.to]).toEqual([9, 2]);
    expect(forward(s)!.page).toEqual(author);
  });

  it('关掉了详情再走，回来还是关着的', () => {
    let s = open(start(all), 3);
    s = open(s, null);
    s = back(go(s, trash, { root: true }))!;
    expect(s.detail).toBeNull();
  });

  it('第一次来的页面是新来的：开了一条、关着说定了都算来过，离开再回来不再是新来的', () => {
    // 防：进列表自动打开第一条只在第一次来时做（DESIGN.md「交互」）；关掉了详情、离开再回来，又被自动打开
    let s = start(all);
    expect(s.fresh).toBe(true);
    s = open(s, null);
    expect(s.fresh).toBe(false);
    s = go(s, trash, { root: true });
    expect(s.fresh).toBe(true);
    s = open(s, 5);
    expect(s.fresh).toBe(false);
    s = back(s)!;
    expect([s.fresh, s.detail]).toEqual([false, null]);
    s = forward(s)!;
    expect([s.fresh, s.detail]).toEqual([false, 5]);
  });

  it('从侧栏切过去的不出「‹」，从内容里点进去的才出', () => {
    // 防：侧栏是最上一层，从侧栏切过去也出返回按钮（DESIGN.md「交互」返回）
    const fromSidebar = go(start(all), trash, { root: true });
    expect(fromSidebar.deep).toBe(false);
    const fromContent = go(fromSidebar, author, {});
    expect(fromContent.deep).toBe(true);
    expect(fromContent.backTo).toEqual(trash);
    // 退回到侧栏切过去的那一页，又不出了；再前进回来，又出
    const backAgain = back(fromContent)!;
    expect(backAgain.deep).toBe(false);
    expect(forward(backAgain)!.deep).toBe(true);
  });

  it('设置里换着看哪一页不算一步：「返回」一下就回到进设置之前那一页，开着的那条也回来', () => {
    // 防：在设置里点了几个分类，要按好几下「返回」才出得去（设置是专门的一页，2026-11-18 用户定）
    const library: Page = { source: '设置', path: ['资料库'] };
    const about: Page = { source: '设置', path: ['关于'] };
    const reading = open(start(all), 7);
    const inSettings = go(go(go(reading, library, { root: true }), about, { root: true }), library, { root: true });
    expect(inSettings.page).toEqual(library);
    expect(inSettings.backTo).toEqual(all);
    const out = back(inSettings)!;
    expect(out.page).toEqual(all);
    expect(out.detail).toBe(7);
    expect(canGo(out, 'back')).toBe(false);
    // 前进回去，是刚才最后看的那一页设置
    expect(forward(out)!.page).toEqual(library);
  });

  it('最多记 200 步，最早的丢掉', () => {
    let s = start(all);
    for (let i = 0; i < 250; i++) s = go(s, { source: 'x', path: ['作者', `a${i}`] }, {});
    let steps = 0;
    for (let next = back(s); next; next = back(next)) {
      s = next;
      steps += 1;
    }
    expect(steps).toBe(200);
  });
});

describe('分类那一页（第 13 张工单）', () => {
  it('认得出是哪个分类；写坏了的不算', () => {
    expect(categoryOf(categoryPage('x', 3))).toBe(3);
    expect(categoryOf({ source: 'x', path: ['分类', 'abc'] })).toBeNull();
    expect(categoryOf({ source: 'x', path: ['分类'] })).toBeNull();
    expect(categoryOf({ source: 'x', path: [] })).toBeNull();
  });

  it('换来源：分类、尚未归类、废纸篓跟着走，别的回到新来源的全部；点正在看的来源回到它的全部', () => {
    // 防：在「生图提示词」里点公众号，跳到公众号的全部（它们共用一套分类，选中了就不该动）
    expect(sourcePage(categoryPage('x', 3), 'wechat')).toEqual(categoryPage('wechat', 3));
    // 图片有自己的一套分类：那边没有这个分类，回到全部（防：右边空着，说「没有这个分类」）
    expect(sourcePage(categoryPage('x', 3), 'image')).toEqual({ source: 'image', path: [] });
    expect(sourcePage(categoryPage('image', 5), 'x')).toEqual({ source: 'x', path: [] });
    expect(sourcePage({ source: 'x', path: ['尚未归类'] }, 'image')).toEqual({ source: 'image', path: ['尚未归类'] });
    expect(sourcePage({ source: 'x', path: ['废纸篓'] }, 'wechat')).toEqual({ source: 'wechat', path: ['废纸篓'] });
    expect([inPrompts(promptsPage()), sourcePage(promptsPage(), 'wechat')]).toEqual([true, { source: 'wechat', path: [] }]);
    expect([inAssistant(reportPage(4)), sourcePage(reportPage(4), 'wechat')]).toEqual([true, { source: 'wechat', path: [] }]);
    const pages = [reportPage(4), assistantPage(), { source: '助手', path: ['报告', '四'] }, { source: 'x', path: ['报告', '4'] }];
    expect(pages.map(reportOf)).toEqual([4, null, null, null]);
    expect([editPage(7), reportPage(7), assistantPage()].map(editOf), '改过的一批和报告编号一样也分得开').toEqual([7, null, null]);
    expect(reportOf(editPage(7))).toBeNull();
    expect([checkPage(), editPage(7), assistantPage()].map(inCheck)).toEqual([true, false, false]);
    expect([inAssistant(checkPage()), editOf(checkPage()), reportOf(checkPage())]).toEqual([true, null, null]);
    expect([editsPage(), editPage(7), assistantPage()].map(inEdits)).toEqual([true, false, false]);
    // 报告的废纸篓不是收藏的废纸篓（防：当成收藏的，去要一份没有的列表，换来源时还跟着走）
    expect([inBin(binPage()), inTrash(binPage()), sourcePage(binPage(), 'x')]).toEqual([true, false, { source: 'x', path: [] }]);
    // 尚未归类各来源各算各的：换来源换成那个来源的尚未归类（待定第 31 张）
    expect(sourcePage({ source: 'x', path: ['尚未归类'] }, 'wechat')).toEqual({ source: 'wechat', path: ['尚未归类'] });
    expect(sourcePage({ source: 'x', path: ['作者', 'amu'] }, 'wechat')).toEqual({ source: 'wechat', path: [] });
    expect(sourcePage(categoryPage('x', 3), 'x')).toEqual({ source: 'x', path: [] });
    expect(sourcePage({ source: '设置', path: ['通用'] }, 'x')).toEqual({ source: 'x', path: [] });
    // 作者是一个来源里的：换来源不跟着走（作者目录也一样）
    expect(sourcePage(directoryPage('x'), 'wechat')).toEqual({ source: 'wechat', path: [] });
  });
});

describe('作者那几页（第 14 张工单）', () => {
  it('作者目录、一个作者的作者页认得出，分得开', () => {
    expect(authorOf(authorPage('x', '9001'))).toBe('9001');
    expect(inDirectory(authorPage('x', '9001'))).toBe(false);
    expect(inDirectory(directoryPage('x'))).toBe(true);
    // 防：作者目录被当成编号是空的作者页
    expect(authorOf(directoryPage('x'))).toBeNull();
    expect(authorOf(categoryPage('x', 3))).toBeNull();
    expect(authorOf({ source: 'x', path: ['作者', ''] })).toBeNull();
  });
});

describe('搜索结果那一页（第 18 张工单）', () => {
  it('认得出，条件原样拿得回来；别的页不是', () => {
    const found = searchPage('x', 'q=%E6%8F%90%E7%A4%BA%E8%AF%8D');
    expect(inSearch(found)).toBe(true);
    expect(searchText(found)).toBe('q=%E6%8F%90%E7%A4%BA%E8%AF%8D');
    for (const other of [all, trash, author, categoryPage('x', 3), { source: 'x', path: ['搜索'] }]) expect(searchText(other)).toBeNull();
  });

  it('从内容里搜进来出「‹」；换一组条件记一步，退回上一组、再退回全部（新原型 检查/搜索面板.js）', () => {
    const s1 = go(start(all), searchPage('x', 'q=a'), {});
    expect(s1.deep).toBe(true);
    expect(s1.backTo).toEqual(all);
    const s2 = go(s1, searchPage('x', 'q=a&作者=u'), {});
    expect(back(s2)!.page).toEqual(searchPage('x', 'q=a'));
    expect(back(back(s2)!)!.page).toEqual(all);
    // 同一组条件再搜一回：不记步
    expect(go(s2, searchPage('x', 'q=a&作者=u'), {})).toBe(s2);
  });

  it('在搜索结果里点侧栏另一个来源：到新来源的全部（条件不跟着走）', () => {
    expect(sourcePage(searchPage('x', 'q=a'), 'wechat')).toEqual({ source: 'wechat', path: [] });
  });
});

describe('换掉当前页（合并掉的主题）', () => {
  it('不记步：返回回到它之前那一页，前进那一串不动', () => {
    const a = kbPage();
    const gone = kbPage(['topic', 'n1']);
    const kept: Page = kbPage(['topic', 'n2']);
    const state = replace(go(start(a), gone, {}), kept);
    expect(state.page).toEqual(kept);
    expect(back(state)!.page).toEqual(a);
  });
});

describe('看一条收藏的原文', () => {
  const topic = kbPage(['topic', 'n1']), one = originalPage('x/101', 'n1'), other = originalPage('youtube/7', 'n1');

  it('是从主题页点进来的：回主题页就是退一步，还能再前进（防：来回点几趟，「返回」要按一长串）', () => {
    const s = returnTo(go(go(start(all), topic, {}), one, {}), topic);
    expect(s.page).toEqual(topic);
    expect(forward(s)!.page).toEqual(one);
    expect(back(s)!.page).toEqual(all);
  });

  it('中间又换着看过别的几条、或者不是从主题页来的：走过去，退回来还是刚才那条', () => {
    const between = returnTo(go(go(go(start(all), topic, {}), one, {}), other, {}), topic);
    expect([between.page, back(between)!.page]).toEqual([topic, other]);
    const straight = returnTo(go(start(all), one, {}), topic);
    expect([straight.page, back(straight)!.page]).toEqual([topic, one]);
  });

  it('认得出是从哪个主题看的；没长到树上的收藏没有主题', () => {
    const others = [originalPage('x/101'), kbPage(['node', 'n2']), kbPage()];
    expect([topic, one, ...others].map((page) => topicAt(page.path))).toEqual(['n1', 'n1', undefined, undefined, undefined]);
  });
});

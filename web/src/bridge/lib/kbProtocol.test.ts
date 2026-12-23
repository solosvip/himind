// 知识库那几条的格式（第 1 段第 34 张工单）：后台回的知识库、一条条目、判断结果、入库结果网页读得懂；网页发的判断结果只带你勾上的相关条目。
// 这一段后台还没有知识库，只有检查里的假外框照这份回；第 4 段后台照它写。
import { describe, expect, test } from 'vitest';
import { parseAdded, parseDraft, parseFull, parseKb, parsePlan, planBody } from './kbProtocol';

const entry = { id: 3, type: '深度参考', dir: '提示词', title: '黄昏街拍', added_on: '2026-10-18', updated_on: '2026-10-19', tags: ['生图'], source: { item: 7, label: '推文 · 阿木' }, abstract: '一句话' };
const full = { ...entry, body: '## 内容详情\n\n正文', related: [1, 2], path: '/资料库/知识库/提示词/黄昏街拍.md' };
const plan = {
  title: '黄昏街拍',
  type: '深度参考',
  dir: '提示词',
  tags: ['生图', 'AI'],
  why: { type: '外部资料的深度编译', dir: '按场景归类' },
  dup: { id: 1, title: '旧的那条' },
  dup_choice: '新建条目',
  related: [
    { id: 1, title: '甲', rel: '共享概念', keep: true },
    { id: 2, title: '乙', rel: '同类对象', keep: false },
  ],
};

describe('后台回的知识库网页读得懂', () => {
  test('知识库：分类、条目类型、条目（日子换成网页的写法）', () => {
    expect(parseKb({ dirs: ['提示词'], types: ['深度参考'], entries: [entry] })).toEqual({
      dirs: ['提示词'],
      types: ['深度参考'],
      entries: [{ id: 3, type: '深度参考', dir: '提示词', title: '黄昏街拍', addedOn: '2026-10-18', updatedOn: '2026-10-19', tags: ['生图'], source: { item: 7, label: '推文 · 阿木' }, abstract: '一句话' }],
    });
  });

  test('一条写得不对整个知识库算读不懂：日子不是按天、编号是 0、出处没写名字', () => {
    // 防：侧栏的数和列表对不上（读懂一半就画）
    expect(parseKb({ dirs: [], types: [], entries: [{ ...entry, added_on: '10月18日' }] })).toBeNull();
    expect(parseKb({ dirs: [], types: [], entries: [{ ...entry, id: 0 }] })).toBeNull();
    expect(parseKb({ dirs: [], types: [], entries: [{ ...entry, source: { item: 7 } }] })).toBeNull();
  });

  test('出处可以没有（自己写的），也可以是收藏已经删了（item 是 null：只写着、点不了）', () => {
    expect(parseFull({ ...full, source: null })?.source).toBeNull();
    expect(parseFull({ ...full, source: { item: null, label: '推文 · 阿木' } })?.source).toEqual({ item: null, label: '推文 · 阿木' });
  });

  test('打开的一条：正文、相关、文件在哪都要有（复制条目路径给 AI 靠它）', () => {
    expect(parseFull(full)).toMatchObject({ body: full.body, related: [1, 2], path: full.path });
    expect(parseFull({ ...full, path: undefined })).toBeNull();
    expect(parseFull({ ...full, related: [0] })).toBeNull();
  });

  test('编好还没入库的草稿编号是 0；不是 0 的不算草稿', () => {
    expect(parseDraft({ ...full, id: 0 })?.id).toBe(0);
    expect(parseDraft(full)).toBeNull();
  });

  test('判断结果：查重怎么办只认那三种；相近条目可以没有', () => {
    expect(parsePlan(plan)).toMatchObject({ dupChoice: '新建条目', dup: { id: 1, title: '旧的那条' }, related: [{ id: 1, keep: true }, { id: 2, keep: false }] });
    expect(parsePlan({ ...plan, dup: null })?.dup).toBeNull();
    expect(parsePlan({ ...plan, dup_choice: '覆盖' })).toBeNull();
    expect(parsePlan({ ...plan, related: [{ id: 1, title: '甲', rel: '共享概念' }] })).toBeNull();
  });

  test('入库结果：新条目的编号和撤销编号都要有（⌘Z 靠撤销编号）', () => {
    expect(parseAdded({ entry: 11, undo: 5 })).toEqual({ entry: 11, undo: 5 });
    expect(parseAdded({ entry: 11 })).toBeNull();
  });
});

test('发给后台的判断结果只带勾上的相关条目，和相近的那一条是哪条', () => {
  // 防：没勾的相关条目也被写进两边的「相关」
  const parsed = parsePlan(plan)!;
  expect(planBody(7, parsed)).toEqual({ item: 7, title: '黄昏街拍', type: '深度参考', dir: '提示词', tags: ['生图', 'AI'], dup: 1, dup_choice: '新建条目', related: [1] });
});

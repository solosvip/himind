// ⌘K 列哪些（第 1 段第 19 张工单，照新原型 检查/命令面板.js）：没打字时对开着的这条能做的事、打地方的名字或拼音回车是去那里、
// 作者和分类拼音首字母找得到、搜到的内容和最后一行「在全部内容中搜索」。
import { describe, expect, test } from 'vitest';
import type { Author, Item } from '../../bridge';
import { results, type Group, type PaletteData } from './results';

const now = new Date(2026, 10, 18, 12);
const author = (id: string, name: string, handle: string, initials: string, count: number): Author => ({ id, name, handle, avatar: null, initials, letter: '#', count, lastSaved: now, pinned: false });
const item = (id: number, lead: string): Item => ({ id, source: 'x', url: '', authorId: 'u-1', authorHandle: 'amu_tools', authorName: '工具箱阿木', avatar: null, lead, media: [], stats: null, needsCompletion: false, read: false, starred: false, trashed: false, categories: [], savedAt: new Date(2026, 10, 18, 9), publishedAt: now });

const data = (more: Partial<PaletteData> = {}): PaletteData => ({
  target: { title: '发现一个宝藏：会议录音直接拖进去\n全程在本地跑', count: 1, starred: false, read: true },
  sidebarShown: true,
  sources: ['x'],
  source: 'x',
  authors: [
    { source: 'x', author: author('u-1', '工具箱阿木', 'amu_tools', 'gjxam', 2) },
    { source: 'x', author: author('u-2', 'Prompt 研究所', 'promptlab', 'pyjs', 3) },
  ],
  categories: [
    { category: { id: 1, name: '生图提示词', initials: 'sttsc', icon: null, parent: null }, count: 132 },
    { category: { id: 2, name: 'AI 工具', initials: 'agj', icon: null, parent: null }, count: 99 },
  ],
  found: null,
  now,
  ...more,
});
const titles = (groups: Group[]) => groups.map((group) => group.title);
const first = (groups: Group[]) => groups[0]?.rows[0]?.title;

describe('没打字', () => {
  test('开着的这条的开头当组名（换行写成空格），每行只写做什么；下面是「操作」；不列地方、作者、分类', () => {
    const groups = results('', data());
    expect(titles(groups)).toEqual(['发现一个宝藏：会议录音直接拖进去 全程在本地跑', '操作']);
    expect(groups[0]!.rows.map((row) => [row.title, row.shortcut])).toEqual([
      ['标星', 'S'],
      ['标为未读', 'U'],
      ['放进分类', 'T'],
      ['复制路径给 AI', '⌘C'],
      ['在浏览器打开原帖', 'O'],
    ]);
    expect(groups[1]!.rows.map((row) => row.title)).toEqual(['隐藏侧栏', '新建分类']);
  });

  test('标过星的写「取消标星」；选着几条时组名写「已选 3 条」，复制写几条，没有「打开原帖」（只对一条）', () => {
    const groups = results('', data({ target: { title: '', count: 3, starred: true, read: false } }));
    expect(groups[0]!.title).toBe('已选 3 条');
    expect(groups[0]!.rows.map((row) => row.title)).toEqual(['取消标星', '标为已读', '放进分类', '复制 3 条的路径给 AI']);
  });

  test('没开着哪条：只有「操作」；侧栏藏着写「显示侧栏」', () => {
    const groups = results('', data({ target: null, sidebarShown: false }));
    expect(titles(groups)).toEqual(['操作']);
    expect(first(groups)).toBe('显示侧栏');
  });
});

describe('打了字', () => {
  test('打地方的名字或拼音：第一行是那个地方（打「设置」回车是去设置，不是对开着的这条做什么）', () => {
    for (const [q, want] of [
      ['设置', '设置'],
      ['sz', '设置'],
      ['fzl', 'X 的废纸篓'],
      ['废纸篓', 'X 的废纸篓'],
      ['x', 'X'],
      ['标星', '标星'],
      ['bx', '标星'],
    ]) {
      expect(first(results(q!, data())), q).toBe(want);
    }
  });

  test('「X 的废纸篓」中文和英文字母之间空一格；去的是现在这个来源的废纸篓', () => {
    const trash = results('fzl', data()).flatMap((group) => group.rows).find((row) => row.key === 'trash');
    expect(trash).toMatchObject({ title: 'X 的废纸篓', act: { kind: 'go', page: { source: 'x', path: ['废纸篓'] } } });
  });

  test('「X 的尚未归类」：打字和拼音首字母都找得到，去的是现在这个来源的尚未归类（待定第 31 张）', () => {
    for (const k of ['尚未归类', 'swgl']) {
      const row = results(k, data()).flatMap((group) => group.rows).find((one) => one.key === 'unsorted');
      expect(row).toMatchObject({ title: 'X 的尚未归类', act: { kind: 'go', page: { source: 'x', path: ['尚未归类'] } } });
    }
  });

  test('作者：名字、@账号、拼音首字母都找得到，收藏多的在前，写哪个来源、几条、@账号；点了去作者页', () => {
    for (const q of ['gj', 'gjxam', '阿木', 'amu']) {
      const group = results(q, data()).find((one) => one.title.startsWith('作者'));
      expect(group?.title, q).toBe('作者 · 1');
      expect(group?.rows[0], q).toMatchObject({ title: '工具箱阿木', sub: 'X · 2 条 · @amu_tools', act: { kind: 'go', page: { source: 'x', path: ['作者', 'u-1'] } } });
    }
  });

  test('分类：名字、拼音首字母都找得到，写几条；点了去这个来源的这个分类', () => {
    for (const q of ['提示词', 'sttsc', 'tsc']) {
      const group = results(q, data()).find((one) => one.title === '分类');
      expect(group?.rows.map((row) => row.title), q).toEqual(['生图提示词']);
      expect(group?.rows[0], q).toMatchObject({ sub: '分类 · 132 条推文', act: { kind: 'go', page: { source: 'x', path: ['分类', '1'] } } });
    }
  });

  test('搜到的内容：一行写开头（换行写成空格、最多 48 个字），下面写来源、作者、什么时候收的；点了到它自己的来源里打开它', () => {
    const long = `提示词${'很长'.repeat(40)}\n第二行`;
    const group = results('提示词', data({ found: [item(7, long), item(8, '短的\n提示词')] })).find((one) => one.title === '内容');
    expect(group?.rows.map((row) => row.title)).toEqual([long.slice(0, 48), '短的 提示词']);
    expect(group?.rows[0]).toMatchObject({ sub: 'X · 工具箱阿木 · 3小时前', act: { kind: 'open', id: 7, source: 'x' } });
  });

  test('最后一行总是「在全部内容中搜索」：对不上什么也有，回车去搜索结果', () => {
    const groups = results('  麒麟  ', data());
    expect(groups.at(-1)).toEqual({ title: '', rows: [expect.objectContaining({ title: '在全部内容中搜索「麒麟」', sub: '列出全部结果', act: { kind: 'search', q: '麒麟' } })] });
    expect(groups).toHaveLength(1);
  });

  test('对开着的这条能做的、「操作」里的，名字或拼音对得上的留着；英文不分大小写', () => {
    const groups = results('AI', data());
    expect(groups.find((one) => one.rows.some((row) => row.title === '复制路径给 AI'))).toBeTruthy();
    expect(results('ai', data()).find((one) => one.title === '分类')?.rows.map((row) => row.title)).toEqual(['AI 工具']);
  });
});

describe('知识库（第 34 张，知识库露出来时）', () => {
  test('没进过的多一行「进知识库」（L），进过的是「查看知识库条目」；知识库藏着时都没有', () => {
    const add = results('', data({ target: { ...data().target!, kb: 'add' } }))[0]!.rows.find((row) => row.key === 'kb');
    expect(add).toMatchObject({ title: '进知识库', shortcut: 'L', act: { kind: 'item', act: 'kb' } });
    const view = results('', data({ target: { ...data().target!, kb: 'view' } }))[0]!.rows.find((row) => row.key === 'kb');
    expect(view).toMatchObject({ title: '查看知识库条目', act: { kind: 'item', act: 'kb' } });
    // 防：正式版里露出点了只有假数据的知识库
    expect(results('', data())[0]!.rows.some((row) => row.key === 'kb')).toBe(false);
  });

  test('打「zsk」「知识库」：第一行是去知识库；知识库藏着时没有这个地方', () => {
    expect(first(results('zsk', data({ kb: true })))).toBe('知识库');
    expect(results('知识库', data({ kb: true }))[0]!.rows[0]!.act).toEqual({ kind: 'go', page: { source: '知识库', path: [] } });
    expect(results('zsk', data()).some((group) => group.rows.some((row) => row.key === 'kb'))).toBe(false);
  });
});

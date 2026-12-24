// MD 照 Obsidian 的写法排（新原型 MD写法.js 查的那些，拿新原型的「Obsidian 写法示例」）：每条断言写着防什么问题
import { describe, expect, it } from 'vitest';
import { findHead, headIndex, mdSummary, parseMarkdown, TITLE_ID, type ListGroup, type MdNode } from './document';
import { inline, plain, type Inline } from './inline';

const SAMPLE = `---
tags: [示例, Obsidian]
created: 2026-10-18
---
# Obsidian 写法示例

这篇用来看 himind 能把 Obsidian 里常见的写法排成什么样：**加粗**、*斜体*、~~删除线~~、==高亮==、\`行内代码\`。
同一段里换一行，排出来也是换一行（和 Obsidian 默认一样）。

> [!tip] 开头的属性区
> 文件最上面 --- 包起来的标签、创建日期不显示。

## 链接

- 网址：[Obsidian 帮助](https://help.obsidian.md)，直接写的网址也能点：https://obsidian.md
- 双链到收过的笔记：[[周报模板]]，换个名字显示：[[提示词收藏|我的提示词]]
- 双链到还没收的笔记，颜色淡一些：[[还没写的想法]]
- 这篇里的一节：[[#待办]]，或者 [跳到表格](#表格)

## 表格

| 写法 | 显示成 | 说明 |
| --- | :---: | --- |
| \`**字**\` | **字** | 加粗 |
| \`*字*\` | *字* | 斜体 |
| \`~~字~~\` | ~~字~~ | 删除线 |
| \`==字==\` | ==字== | Obsidian 的高亮 |

## 待办

- [x] 读完第一章
- [x] 摘三句喜欢的话
- [ ] 写一段自己的想法
  - [ ] 和上周的笔记连起来
  - [ ] 发给读书会

---

## 图片

网上的图直接显示：

![湖边的山](https://picsum.photos/id/1018/1200/700)

笔记文件夹里的图，拖进来的只有这一个文件，看不到：

![[读书脑图.png]]

![书页照片](附件/书页照片.jpg)

## 提示框

> [!note]
> 没写标题时，用类型的名字当标题。

> [!warning] 注意
> 黄色的提示框，提醒容易出错的地方。

> [!danger] 别这么做
> 红色的提示框，写最要紧的警告。

> 没有 \`[!类型]\` 的，就是普通引用。`;

const doc = parseMarkdown(SAMPLE);
const all = (nodes: MdNode[]): MdNode[] => nodes.flatMap((n) => [n, ...(n.k === 'quote' || n.k === 'callout' ? all(n.body) : [])]);
const nodes = all([...doc.lead, ...doc.sections.flatMap((s) => s.body)]);
const flat = (xs: Inline[]): Inline[] => xs.flatMap((x) => [x, ...('kids' in x ? flat(x.kids) : [])]);
const inlines = nodes.flatMap((n): Inline[] => {
  if (n.k === 'p') return flat(n.lines.flat());
  if (n.k === 'list') {
    const walk = (gs: ListGroup[]): Inline[] => gs.flatMap((g) => g.items.flatMap((x) => [...flat(x.lines.flat()), ...walk(x.kids)]));
    return walk(n.groups);
  }
  return [];
});
const section = (name: string) => doc.sections.find((s) => s.id === name)!;

describe('整篇', () => {
  it('第一个 # 是标题，放在文件头上；开头 --- 包起来的属性区不显示（防属性区的 tags: 露在正文里）', () => {
    expect(doc.title).toBe('Obsidian 写法示例');
    expect(JSON.stringify(doc)).not.toMatch(/tags:|created:/);
  });

  it('目录：最大的一级标题是一节，后面是各节（防标题里的 ## 被当成第二级、目录空着）', () => {
    expect(doc.toc.map((x) => [x.t, x.lv])).toEqual([
      ['链接', 1],
      ['表格', 1],
      ['待办', 1],
      ['图片', 1],
      ['提示框', 1],
    ]);
    expect(doc.heads[0]).toEqual({ t: 'Obsidian 写法示例', id: TITLE_ID });
  });

  it('同名的两节：后一节记成「名字 2」，下一级进目录第二级，再小的不进（防点目录滑到同名的前一节）', () => {
    const d = parseMarkdown('## 做法\n\n### 第一步\n\n#### 细节\n\n## 做法\n');
    expect(d.toc.map((x) => [x.id, x.lv])).toEqual([
      ['做法', 1],
      ['做法/第一步', 2],
      ['做法 2', 1],
    ]);
    expect(d.sections[0]!.body).toContainEqual(expect.objectContaining({ k: 'h', level: 4, id: '做法/细节' }));
  });

  it('只有一个一级标题、又不在第一行的，是整篇的名字：它和二级标题都算一节（防说明书开头放了张图，目录里别的全缩成它的小标题）', () => {
    const doc = parseMarkdown('![](a.png)\n\n# 小台灯\n\n## 怎么装\n\n### 源码\n\n## 用法\n');
    expect(doc.toc.map((one) => [one.t, one.lv])).toEqual([['小台灯', 1], ['怎么装', 1], ['源码', 2], ['用法', 1]]);
    expect(parseMarkdown('一句\n\n# 一\n\n## 二\n\n# 三\n').toc.map((one) => one.lv)).toEqual([1, 2, 1]);
  });
  it('GitHub 写的「#某一节」：& 两边的空格成了两个连字符，同名的第二节后面加 -1（防说明书里的目录点了没反应）', () => {
    const doc = parseMarkdown('## Install & Use\n\n## 🚀 Quick start\n\n## Usage\n\n## Usage\n\n## Step 2\n');
    expect(findHead(doc, 'install--use')).toBe('Install & Use');
    expect(findHead(doc, '-quick-start')).toBe('🚀 Quick start');
    expect([headIndex(doc, 'usage'), headIndex(doc, 'usage-1'), headIndex(doc, 'usage-2')]).toEqual([2, 3, -1]);
    expect(headIndex(doc, 'step-2')).toBe(4);
  });
  it('「#某一节」不管大小写、标点，空格当连字符；这篇里没有是 null（防点了链接没反应也不说）', () => {
    expect(findHead(doc, '表格')).toBe('表格');
    expect(findHead(parseMarkdown('## My Heading!\n'), 'my-heading')).toBe('My Heading!');
    expect(findHead(doc, '一节#待办')).toBe('待办');
    expect(findHead(doc, '没有这节')).toBeNull();
  });
});

describe('一段里', () => {
  it('加粗、斜体、删除线、高亮、行内代码都认出来，同一段里换一行就是换一行', () => {
    const first = doc.lead[0]!;
    expect(first.k).toBe('p');
    if (first.k !== 'p') return;
    expect(first.lines).toHaveLength(2);
    expect(new Set(flat(first.lines[0]!).map((x) => x.k))).toEqual(new Set(['text', 'b', 'i', 's', 'mark', 'code']));
  });

  it('词中间的 _ 不算斜体，\\* 照原样，%% 注释 %% 和行尾的 ^块编号 不显示', () => {
    expect(inline('file_name_here')).toEqual([{ k: 'text', text: 'file_name_here' }]);
    expect(plain('\\*不是斜体\\*')).toBe('*不是斜体*');
    expect(plain('看得见%%看不见%%的 ^abc-1')).toBe('看得见的');
  });

  it('链接：网址、直接写的网址、双链、别名、这一篇里的一节（防双链露出 [[ ]]、别名显示成原名）', () => {
    const links = inlines.flatMap((x) => (x.k === 'link' ? [[x.to, x.wiki, plain2(x.kids)] as const] : []));
    expect(links).toEqual([
      [{ kind: 'url', url: 'https://help.obsidian.md' }, false, 'Obsidian 帮助'],
      [{ kind: 'url', url: 'https://obsidian.md' }, false, 'https://obsidian.md'],
      [{ kind: 'note', name: '周报模板' }, true, '周报模板'],
      [{ kind: 'note', name: '提示词收藏' }, true, '我的提示词'],
      [{ kind: 'note', name: '还没写的想法' }, true, '还没写的想法'],
      [{ kind: 'section', name: '待办' }, true, '待办'],
      [{ kind: 'section', name: '表格' }, false, '跳到表格'],
    ]);
  });

  it('图片：网上的显示，笔记文件夹里的（![[图]]、相对路径）写找不到（防排成一张裂开的图）', () => {
    expect(inlines.filter((x) => x.k === 'img')).toEqual([{ k: 'img', src: 'https://picsum.photos/id/1018/1200/700', alt: '湖边的山', width: null }]);
    expect(inlines.flatMap((x) => (x.k === 'missing' ? [x.name] : []))).toEqual(['读书脑图.png', '书页照片.jpg']);
    // 资料库里存下的图，窗口自己读的地址（公众号没有原版时的正文）
    expect(inline('![](himind://files/item/7/2.webp?v=9)')).toEqual([{ k: 'img', src: 'himind://files/item/7/2.webp?v=9', alt: '', width: null }]);
    expect(inline('![](himind://settings)')).toEqual([{ k: 'missing', name: 'settings' }]);
    expect(inline('![图|300](https://a.b/c.png)')).toEqual([{ k: 'img', src: 'https://a.b/c.png', alt: '图', width: 300 }]);
  });
});

describe('块', () => {
  it('表格：三列，一行表头、四行内容，第二列按 :---: 居中；格子里的行内代码照原样（防 ** 被当成加粗）', () => {
    const table = section('表格').body[0]!;
    expect(table.k).toBe('table');
    if (table.k !== 'table') return;
    expect(table.head).toHaveLength(3);
    expect(table.rows).toHaveLength(4);
    expect(table.align).toEqual([null, 'center', null]);
    expect(table.rows[0]![0]).toEqual([{ k: 'code', text: '**字**' }]);
  });

  it('待办：五项，两项打了勾，缩进两格的排在上一项下面一层；单独一行 --- 是分隔线', () => {
    const body = section('待办').body;
    const listNode = body[0]!;
    expect(listNode.k).toBe('list');
    if (listNode.k !== 'list') return;
    const items = listNode.groups[0]!.items;
    expect(items.map((x) => x.done)).toEqual([true, true, false]);
    expect(items[2]!.kids[0]!.items.map((x) => x.done)).toEqual([false, false]);
    expect(body.some((x) => x.k === 'hr')).toBe(true);
  });

  it('提示框按类型配颜色，没写标题的用类型的中文名；没有 [!类型] 的还是普通引用', () => {
    const callouts = nodes.flatMap((n) => (n.k === 'callout' ? [[n.tone, plain2(n.title)]] : []));
    expect(callouts).toEqual([
      ['tip', '开头的属性区'],
      ['tip', '笔记'],
      ['warning', '注意'],
      ['danger', '别这么做'],
    ]);
    expect(nodes.filter((n) => n.k === 'quote')).toHaveLength(1);
  });

  it('列表里有编号的、没编号的分开排，不从 1 起的记下从几起', () => {
    const d = parseMarkdown('3. 三\n4. 四\n- 点\n');
    const one = d.lead[0]!;
    expect(one.k === 'list' && one.groups.map((g) => [g.ordered, g.start, g.items.length])).toEqual([
      [true, 3, 2],
      [false, null, 1],
    ]);
  });

  it('代码块里的照原样留着，不当成标题、列表', () => {
    const d = parseMarkdown('```js\n# 不是标题\n- 不是列表\n```\n');
    expect(d.lead).toEqual([{ k: 'code', text: '# 不是标题\n- 不是列表', lang: 'js' }]);
    // 记下 ``` 后面写的语言（代码块左上角写它，待定第 27 张）；后面还写了别的只取第一个词，没写是空的
    expect(parseMarkdown('```python title="a.py"\nprint(1)\n```').lead).toEqual([{ k: 'code', text: 'print(1)', lang: 'python' }]);
    expect(parseMarkdown('```\nplain\n```').lead).toEqual([{ k: 'code', text: 'plain', lang: '' }]);
  });
});

it('摘要：取正文第一段，去掉写法记号，最多 80 个字（防拖进来的 MD 列表里一行摘要露出 ** ==）', () => {
  const s = mdSummary(SAMPLE);
  expect(s.startsWith('这篇用来看 himind 能把 Obsidian 里常见的写法排成什么样：加粗、斜体、删除线、高亮、行内代码。')).toBe(true);
  expect(s.length).toBeLessThanOrEqual(80);
  expect(mdSummary('# 只有标题\n\n- 列表\n')).toBe('');
});

function plain2(xs: Inline[]): string {
  return flat(xs)
    .map((x) => (x.k === 'text' || x.k === 'code' ? x.text : ''))
    .join('');
}

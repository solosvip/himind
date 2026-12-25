// 假外框里点开一个 GitHub 项目要的（GitHub这条线第 04 张）：话题、官网、许可证、归没归档，说明书全文；说明书是英文的能翻。全是编的。
// 有中文介绍的那几个写在 fakeIntros.ts。
// 每个项目照先后轮着来：大多有一份英文说明书；hanzi-kit 是中文的；pebble-works 什么都没写、没有说明书；bookmark-attic 已归档；
// lens-ocr 的有几万字；名字特别长的那个，说明书开头先放一张图、大标题在后面，还有两节同名。
import type { ProjectCoverChoice } from '../coversProtocol';
import type { WireItem } from '../protocol';
import type { FakeArticles } from './fakeArticle';
import { fakeIntro } from './fakeIntros';
import { fakeFile } from './fakePaths';
import { picture } from './pictures';

const CODE = '```';

const english = (name: string, line: string, image: string) => `# ${name}

**${line}**

Start with [Install](#install), or jump to [What it can read](#what-it-can--cannot-read). The [full guide](https://docs.example.com/${name}) has more.

![](${image})

## Why ${name}

- **Local by default.** Everything stays on your computer.
- **Answers with receipts.** Every result links to its source.
- **No account, no key.** Works out of the box, bring your own model if you like.

## Install

${CODE}
brew install made-up/tap/${name}
${name} serve ~/Documents/research --port 4173 --watch --include "**/*.md" --exclude "**/node_modules/**" --log-level verbose
${CODE}

Then open \`http://localhost:4173\` and look around.

### From source

You need a recent toolchain. Clone the repository and run \`make install\`.

## What it can & cannot read

| Kind | Formats | Notes | Since | Limits |
| --- | --- | --- | --- | --- |
| Web | URL, HTML, MHTML | Keeps images and tables | 0.1 | 60 MB per page |
| Documents | PDF, DOCX, EPUB | Scanned pages go through OCR | 0.4 | 2,000 pages |
| Notes | Markdown, wikis | Follows links between notes | 0.7 | None |

## Folder layout

${CODE}
${name}/
├── src/            the program itself
│   ├── index/      reads files, builds the index
│   └── serve/      answers questions over HTTP
├── docs/           the guide
└── examples/       small folders to try it on
${CODE}

## Ask better questions

> Ask about one thing at a time. A short question beats a long one.

1. Start with a folder you know well, so you can judge the answers.
2. Pin the sources that matter. Pinned files are always read first.
3. Say "show me" when you want the paragraph instead of a summary.

## License

MIT
`;

const CHINESE = `# 汉字工具箱

给网页配中文字体，只带页面上用到的那些字。

先看[怎么装](#怎么装)，再看[常见问题](#常见问题)。

## 怎么装

${CODE}
cargo install hanzi-kit
hanzi-kit pick ./site --font 思源宋体
${CODE}

## 常见问题

### 字没换过来

先确认页面写了 \`lang="zh"\`，再重新跑一遍。

### 文件还是太大

加上 \`--common 3500\`，只留常用的三千五百个字。
`;

const LATE_TITLE = (image: string) => `![](${image})

# A longer title than the repository itself

A small, opinionated toolkit.

## Usage

Run it once.

### Options

None yet.

## Usage

The second section with the same name, see [the first one](#usage) and [this one](#usage-1).
`;

/** 几万字的一份：一百二十节，有代码、有表格 */
function huge(): string {
  const line = 'This part explains one more option in detail, what it changes, when to reach for it, and what to check when the result looks wrong.';
  const table = [
    '| Option | Default | Meaning |',
    '| --- | --- | --- |',
    '| `--table` | off | Keep tables as tables |',
    '| `--rotate` | auto | Straighten the page first |',
  ].join('\n');
  const part = (n: number) => [
    `## Part ${n}`,
    `${line} ${line} ${line}`,
    n % 3 === 1 ? `${CODE}\nlens-ocr read page-${n}.png --language zh --table --output page-${n}.md\n${CODE}` : `- Option ${n}a\n- Option ${n}b`,
    n % 5 === 1 ? table : 'See the next part for the rest.',
  ];
  return ['# Lens OCR', 'A very long manual.', ...Array.from({ length: 120 }, (_, n) => part(n + 1)).flat()].join('\n\n');
}

/** 说明书全文；没有是 null */
function readme(item: WireItem, index: number): string | null {
  const image = picture(item.id + 700_000, 1280, 720);
  if (index === 3) return huge();
  if (index === 4) return CHINESE;
  if (index === 22) return null;
  if (index === 23) return LATE_TITLE(image);
  const line = index === 1 ? 'A local-first knowledge base you can ask questions to.' : `A made-up project called ${item.lead}.`;
  return english(item.lead, line, image);
}

/** 照后台的样子按空行分段，``` 围着的不分（MarkdownBlocks.swift） */
function paragraphs(text: string): string[] {
  const out: string[] = [];
  for (const part of text.trimEnd().split('\n\n')) {
    const last = out.at(-1);
    const open = last !== undefined && last.split(CODE).length % 2 === 0;
    if (open) out[out.length - 1] = `${last}\n\n${part}`;
    else if (part) out.push(part);
  }
  return out;
}

/** 能换的封面：大多只有原来的；tidepool 还有从 HiGitHub 搬来的、自己选过的各一张 */
function covers(item: WireItem, index: number): ProjectCoverChoice[] {
  const original: ProjectCoverChoice = { name: 'original', kind: 'original', at: null, current: true, src: null };
  if (index !== 1) return [original];
  const one = (name: string, kind: ProjectCoverChoice['kind'], at: Date | null, seed: number) =>
    ({ name, kind, at, current: false, src: picture(item.id + seed, 1200, 600) });
  return [original, one('HiGitHub', 'moved', null, 20), one('own-1795000000', 'own', new Date(2026, 10, 18, 9, 30), 30)];
}

/** 给一个项目摆上点开要的两份：存下了什么（资料和说明书）、能翻译的详情。kinds：一轮有几个项目 */
export function putProjectPage(item: WireItem, order: number, kinds: number, articles: FakeArticles, details: Map<number, unknown>): void {
  const index = order % kinds;
  const text = readme(item, index);
  const bare = index === 22;
  const introduced = fakeIntro(item.lead, item.article?.summary ?? '');
  const written = item.article?.where?.toLowerCase().replaceAll(' ', '-') ?? 'awesome-list';
  articles.set(item.id, {
    original: false,
    text,
    project: {
      topics: bare ? [] : ['self-hosted', 'command-line', written, 'local-first'],
      website: bare || index % 3 === 1 ? null : `https://${item.lead}.example.com`,
      license: bare ? null : 'MIT',
      archived: index === 21,
      intro: introduced?.intro ?? null,
      readme: null,
      // 平时选着写介绍的模型、都写好了；没写的几种样子由检查摆
      introState: null,
      draft: null,
      covers: covers(item, index),
      // 重做到哪了由 fakeProjectCovers 在回话时添上
      redraw: null,
    },
  });
  const blocks = paragraphs(text ?? '');
  details.set(item.id, {
    id: item.id,
    source: item.source,
    url: item.url,
    saved_at: item.saved_at,
    file: fakeFile(item),
    root: {
      id: item.source_id,
      url: item.url,
      author_handle: item.author_handle,
      author_name: item.author_name,
      avatar: item.avatar,
      text: '',
      media: [],
      quote: [],
      article: {
        title: introduced?.description ?? item.article?.summary ?? '',
        blocks: text === null ? [] : blocks.map((one) => ({ kind: 'markdown', text: one })),
      },
      ...(text !== null && index !== 4 ? { translatable: true } : {}),
    },
    thread: [],
    comments: [],
  });
}

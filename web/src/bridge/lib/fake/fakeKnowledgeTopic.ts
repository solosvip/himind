// 假外框的一个主题页：树上点哪个主题都照同一副内容编（冲咖啡的事，全是编的），换名字和它在树上的位置。
// 来源指向假外框里真有的收藏，点得进去；只有一条收藏的主题只剩一个来源；没写成正文的只列说法。
// 页面地址带 ?kbpage=whole 换成正文里几样东西齐全的那一副（fakeKnowledgeWhole.ts），judged 是开头写了结论的那一副（fakeKnowledgeJudged.ts），rows、long 是一行一件事的（fakeKnowledgeRows.ts）。
import type { WireItem } from '../protocol';
import { JUDGED } from './fakeKnowledgeJudged';
import { LONG, ROWS } from './fakeKnowledgeRows';
import { WHOLE } from './fakeKnowledgeWhole';
import { entryAt, lookEntry, quotesAsked } from './fakeLibrary';
import { DIRECTIONS } from './fakeLibraryWords';
import { usesOf } from './fakeKnowledgeUses';

export interface AskedTopic {
  id: string;
  name: string;
  items: number;
  written: boolean;
  updated_at: string;
  path: { id: string; name: string }[];
  /** 同一处的别的主题 */
  siblings: { id: string; name: string }[];
  /** 归在哪几页下面、下面又有哪几页 */
  above?: { id: string; name: string }[];
  below?: { id: string; name: string }[];
}

/** 这四条照先后哪天存的：按存入顺序看时，一条在一条后面 */
const SAVED = ['2026-10-02T03:20:00Z', '2026-10-19T11:05:00Z', '2026-11-06T02:40:00Z', '2026-11-28T08:15:00Z'];
/** 原文哪天发的：第二条没写日子，第四条原文已删 */
const PUBLISHED = ['2026-10-01T02:00:00Z', null, '2026-11-05T06:30:00Z', null];

/** 页面地址带 ?kbitems=14：一共 14 条收藏，多出来的都存得更晚，原文已删，说的都是同一句；?kbitems=1 只有头一条 */
const itemsAsked = () => Number(new URLSearchParams(globalThis.location?.search ?? '').get('kbitems') ?? 0);

/** 页面地址带 ?kbsites=12：查得细的一页，讲时间的那一句另外翻过 12 处原始出处 */
const sitesAsked = () => Number(new URLSearchParams(globalThis.location?.search ?? '').get('kbsites') ?? 0);
function manualsOf(said: Said): NonNullable<Said['checked']> {
  const many = said.id === 'sk3m7qz0005' ? sitesAsked() : 0;
  return Array.from({ length: many }, (_, i) => [`https://example.org/manual/${i + 1}`, '两分半到三分钟滴完', 'origin', `第 ${i + 1} 份说明书`]);
}

/** 页面地址带 ?kbwrong=4：另外还有这么多句查下来有误的 */
const wrongAsked = () => Number(new URLSearchParams(globalThis.location?.search ?? '').get('kbwrong') ?? 0);
const RUMORS = ['水越硬冲出来越香', '豆子放冰箱才新鲜', '倒水要一直画圈才均匀', '泡沫越多说明豆子越好', '滤杯越贵越不会酸', '深烘的豆子咖啡因更多'];
const wrongs = (): Said[] => RUMORS.slice(0, wrongAsked()).map((text, i) => ({
  id: `sk3m7qz010${i + 1}`, facet: 3, kind: '事实', text, mark: 'wrong', why: '自己对着喝过，喝不出差别', by: [[i % 4, `${text}，信我`]],
}));

/** 页面地址带 ?kbsame=1：头一条、第三条是同一个人写的，标题开头也一样；第二条是自己拖进来的文件，没写作者 */
const sameAsked = () => new URLSearchParams(globalThis.location?.search ?? '').has('kbsame');
const SAME = [
  { author: '工具箱阿木', title: '手冲笔记第一部分：发酸怎么办' },
  { source: 'file', author: '', title: '我的烘豆记录' },
  { author: '工具箱阿木', title: '手冲笔记第一部分：滴得太快怎么办' },
];

/** 左边列谁：假外框里每个来源头一条收藏；没有的那样当作原文已删 */
function sourcesOf(items: readonly WireItem[]) {
  const real = ['x', 'youtube', 'wechat', 'xiaohongshu'].map((source, i) => {
    const one = items.find((item) => item.source === source);
    const gone = !one || source === 'xiaohongshu', sourceId = one?.source_id ?? `sample-${i + 1}`;
    return {
      key: `${source}/${sourceId}`,
      ...(gone ? {} : { id: one.id }),
      source,
      source_id: sourceId,
      author: one?.author_name ?? ['豆子记录员', '一间小咖啡', '冲煮笔记', '周末烘豆'][i]!,
      title: ['手冲总是酸，我只改了一样就好了', '一支视频讲清手冲水温', '一张表：多少豆子、多少水、滴多久', '浅烘豆子酸不是你的问题'][i]!,
      saved_at: SAVED[i]!,
      ...(PUBLISHED[i] ? { published_at: PUBLISHED[i] } : {}),
      url: `https://example.org/sample/${i + 1}`,
      state: gone ? 'deleted' : 'here',
      ...(sameAsked() ? SAME[i] : {}),
    };
  });
  const more = Array.from({ length: Math.max(0, itemsAsked() - real.length) }, (_, i): (typeof real)[number] => ({
    key: `x/more-${i + 1}`, source: 'x', source_id: `more-${i + 1}`, author: `试喝员 ${i + 1}`, title: `第 ${i + 1} 回试喝记下的`,
    saved_at: `2026-12-${String(i + 1).padStart(2, '0')}T02:00:00Z`, url: `https://example.org/sample/more/${i + 1}`, state: 'deleted',
  }));
  return [...real, ...more];
}

/**
 * 一处原话照页面地址里的 kbquotes 换样子：real 换成那条收藏里现成的头一句（去那条收藏能标亮）；
 * old 是头一处后来改过、第二处在原文里找不到了，说法相反的那一份也移出了知识库；不带就是编的那一句
 */
function quoteShown(quote: string, nth: number, item: WireItem | undefined) {
  const asked = quotesAsked();
  if (asked === 'old' && nth === 0) return { text: quote, state: 'changed', now: `${quote}（后来改过）` };
  if (asked === 'old' && nth === 1) return { text: quote, state: 'missing' };
  const own = asked === 'real' ? item?.lead.split(/[\n。！？!?]/).find((part) => part.trim().length >= 6) : undefined;
  return { text: own?.trim().slice(0, 60) ?? quote, state: 'found' };
}

export interface Said {
  /** 照后台起的号写：字母、数字混着。全写成数字，页面只认数字也看不出来 */
  id: string;
  facet: number;
  kind: string;
  text: string;
  mark: string;
  why: string;
  /** 哪几个来源（下标）、各自的原话；against 是那一处说的相反，adds 是说原来那句的，跟着换掉的那句来。查证时补上的没有来源 */
  by: [number, string, boolean?, 'adds'?][];
  /** 几处都是转述的：最早是谁说的 */
  who?: string;
  /** 网址、那一页怎么说的、是哪种、叫什么。以前查的没有后两样 */
  checked?: [string, string, ('origin' | 'third')?, string?][];
  /** 哪个来源（下标）的那句原话差在哪 */
  faults?: Record<number, ['missing' | 'wrong' | 'outdated', string]>;
  unused?: string;
  /** 照一行写的：小名字、短句这些；also 是同一处的第几个主题 */
  row?: {
    label?: string; short?: string; holds?: string; since?: string; until?: string; doubt?: string; newer?: { why: string; claim?: string };
    whole?: boolean; was?: string[]; also?: number[];
  };
}

/** 不算数了的一句：over 是哪个来源（下标）一来就不算了，by 是当时谁说的 */
interface Old {
  id: string;
  facet: number;
  label?: string;
  short?: string;
  text: string;
  state: 'ended' | 'changed' | 'wrong';
  until?: string;
  why: string;
  became?: string;
  over: number;
  by: [number, string];
}

/** 一页写了什么：段落写第几面、谁写的、什么字 */
export interface PageScript {
  line: string;
  facets: readonly string[];
  said: readonly Said[];
  paragraphs: readonly [number, 'ai' | 'user', string][];
  gaps: readonly { text: string; why: string }[];
  /** 哪几节收着时写的一句，照第几面 */
  lines?: Readonly<Record<number, string>>;
  aliases?: readonly string[];
  /** 归在同一处头一个主题下面，后两个归在它下面 */
  near?: boolean;
  past?: readonly Old[];
  /** who 是哪个来源（下标） */
  timeline?: readonly { on: string; published?: boolean; text: string; claims: string[]; olds: string[]; who: number }[];
}

export const SAID: readonly Said[] = [
  {
    id: 'sk3m7qz0001', facet: 0, kind: '做法', text: '发酸先把豆子磨细一点', mark: 'confirmed', why: '两条收藏都这么说，冲煮协会的说明也是这个道理',
    by: [[0, '酸就先磨细一格，别的先别动'], [2, '两分钟就滴完的，磨细一点再来']],
    checked: [['https://example.org/brewing/extraction', '磨得越细，水带出来的东西越多', 'third', '冲煮协会']],
  },
  {
    id: 'sk3m7qz0002', facet: 0, kind: '做法', text: '一次只动一样，冲一杯尝一杯', mark: 'single', why: '只有一条收藏这么说，没找到别的出处',
    by: [[0, '一次只拧一格，冲一杯尝一杯，两样一起改你就不知道是谁起的作用']],
  },
  {
    id: 'sk3m7qz0003', facet: 1, kind: '数据', text: '浅烘的豆子，水温到九十二度以上才不酸', mark: 'confirmed', why: '作者拿十二杯对着喝过；另一家的说明写的是九十到九十六度',
    by: [[1, '浅烘我都用九十二度往上，低了就是一股生酸']], faults: { 1: ['missing', '只试了浅烘的豆子，深烘的没试'] },
    checked: [['https://example.org/brewing/temperature', '常见建议水温在九十到九十六度之间']],
  },
  {
    id: 'sk3m7qz0004', facet: 1, kind: '做法', text: '用刚烧开的水直接冲', mark: 'disputed', why: '两条收藏说法相反',
    by: [[0, '水开了直接冲，别等'], [1, '冲到九十六度就发苦了，烧开放半分钟', true]],
  },
  {
    id: 'sk3m7qz0005', facet: 2, kind: '数据', text: '十五克豆子配二百五十克水，两分半到三分钟滴完', mark: 'confirmed', why: '作者的表和另一条收藏对得上',
    by: [[2, '十五克粉，两百五十克水，两分半到三分钟']],
  },
  {
    id: 'sk3m7qz0006', facet: 1, kind: '事实', text: '闷蒸要够一分钟，香气才出得来', mark: 'wrong', why: '查到的两处说明都写三十到四十秒就够，一分钟容易过度萃取',
    by: [[2, '闷蒸一分钟再往下倒']], faults: { 2: ['wrong', '说要一分钟，说明书写的是三四十秒'] },
    checked: [
      ['https://example.org/brewing/bloom', '闷蒸三十到四十秒', 'origin', '冲煮说明书'],
      // 名字带一长串说明的：依据那一栏里要折行写全，左边只写前半截
      ['https://example.org/forum/bloom', '试了十来回，三十秒和一分钟喝不出差别', 'third', '咖啡论坛（用的是六十克粉的大滤杯，不是这里说的十五克）'],
    ],
  },
  {
    id: 'sk3m7qz0007', facet: 3, kind: '观点', text: '浅烘本来就该带点酸', mark: 'opinion', why: '这是喜好，不是能查证的事',
    by: [[3, '浅烘不酸就不叫浅烘了']],
  },
  {
    id: 'sk3m7qz0008', facet: 3, kind: '事实', text: '豆子开封两周以后风味掉得很快', mark: 'single', why: '只有一条收藏这么说',
    by: [[1, '开封两周就别指望香味了']], unused: '说的是存放，和调酸关系不大',
  },
];

const PARAGRAPHS: PageScript['paragraphs'] = [
  [0, 'ai', '**先磨细，别的先别动。** 水流得太快，好味道还没出来，只剩酸[^sk3m7qz0001]。一次只拧一格，冲一杯尝一杯；两样一起改，不知道是谁起的作用[^sk3m7qz0002]。'],
  [1, 'ai', '**再把水温往上提。** 浅烘的豆子要九十二度以上[^sk3m7qz0003]。要不要用刚烧开的水，两边说法不一样：一个说直接冲，一个冲到九十六度就发苦[^sk3m7qz0004]。'],
  [2, 'ai', '**看总共滴了多久。** 十五克豆子配二百五十克水，两分半到三分钟滴完算正常[^sk3m7qz0005]。'],
  [3, 'ai', '两样都试过还是酸，多半是豆子本身：浅烘保留的果酸多，本来就是这个味道[^sk3m7qz0007]。'],
  [3, 'user', '自己记一笔：手上这包浅烘，磨到第 14 格就不酸了。'],
];

const SOUR: PageScript = {
  line: '先磨细一点，再把水温提高两三度；两样都试过还酸，多半是豆子烘得浅，本来就是这个味道。',
  facets: ['先调哪样', '水温', '时间', '豆子本身'],
  said: SAID,
  paragraphs: PARAGRAPHS,
  gaps: [{ text: '磨豆机没有刻度怎么办', why: '现有收藏用的都是带刻度的磨豆机' }],
};

const pageAsked = () => new URLSearchParams(globalThis.location?.search ?? '').get('kbpage');
/** 页面地址要的是几样东西齐全的那一副 */
export const wholeAsked = () => pageAsked() === 'whole';
const SCRIPTS: Record<string, PageScript> = { whole: WHOLE, judged: JUDGED, rows: ROWS, long: LONG };
const scriptAsked = () => SCRIPTS[pageAsked() ?? ''] ?? SOUR;

export function fakeTopicPage(asked: AskedTopic, items: readonly WireItem[]) {
  const asks = scriptAsked(), script = { ...asks, said: [...asks.said, ...wrongs()] }, all = sourcesOf(items);
  const alone = asked.items === 1 || itemsAsked() === 1, sources = alone ? all.slice(0, 1) : all;
  const facet = (i: number) => `f${String(i + 1).padStart(10, '0')}`;
  const common = script.said.find((said) => said.by.length > 1);
  const later = sources.slice(SAVED.length).map(({ author }, i): Said['by'][0] => [SAVED.length + i, `${author}也这么说`]);
  const byOf = (said: Said) => (said === common ? [...said.by, ...later] : said.by);
  // 每个来源各拆出的那一条，条目列表里真有的。有用户自己建的查阅方向时（?kbown）是它拆的，有自己的列表和条目页
  const own = DIRECTIONS[5];
  const look = (i: number) => (own ? { ...entryAt(own, i), on_tree: false } : { ...lookEntry(i), on_tree: true });
  const entries = [look(1), look(3), { ...entryAt(DIRECTIONS[3]!, 0), on_tree: false }, look(8)];
  const backed = (i: number, id: string, text: string, quote: string, nth = 0) => {
    const entry = entries[i % entries.length]!;
    return {
      claim: `c${id.slice(1)}${i}`, entry: entry.id, title: entry.title, ...(entry.on_tree ? { on_tree: true } : {}), item: sources[i]!.key,
      relation: 'same', text, quotes: [quoteShown(quote, nth, items.find((item) => item.id === sources[i]!.id))],
    };
  };
  const rowOf = ({ row }: Said) => row && { ...row, row: true, ...(row.also ? { also: row.also.flatMap((at) => asked.siblings[at] ?? []) } : {}) };
  const claims = script.said.filter((said) => !said.by.length || said.by.some(([i]) => i < sources.length)).map((said) => ({
    id: said.id,
    facet: facet(said.facet),
    kind: said.kind,
    text: said.text,
    mark: alone && said.mark === 'confirmed' ? 'single' : said.mark,
    why: said.why,
    supports: byOf(said)
      .filter(([i]) => i < sources.length)
      .map(([i, quote, against, adds], nth) => ({
        ...backed(i, said.id, said.text, quote, nth),
        ...(said.who ? { from: 'relayed', who: said.who } : {}),
        relation: against ? 'against' : (adds ?? 'same'),
        ...(adds ? { was: true } : {}),
        ...(said.faults?.[i] ? { fault: said.faults[i][0], note: said.faults[i][1] } : {}),
        ...(against && quotesAsked() === 'old' ? { removed: true } : {}),
      })),
    checked: [...(said.checked ?? []), ...manualsOf(said)].map(([url, says, role, name]) => ({ url, says, on: '2026-12-20', ...(role ? { role, name } : {}) })),
    edited_fields: [],
    ...(said.unused ? { unused: said.unused } : {}),
    ...rowOf(said),
  }));
  const past = (script.past ?? []).filter((old) => old.by[0] < sources.length).map(({ facet: at, over, by: [i, quote], ...old }) => ({
    ...old, facet: facet(at), mark: 'single', support: backed(i, old.id, old.text, quote), ...(sources[over] ? { over: sources[over].key } : {}),
  }));
  const timeline = (script.timeline ?? []).filter((one) => one.who < sources.length)
    .map(({ who, ...one }) => ({ ...one, who: [sources[who]!.author], item: sources[who]!.key }));
  const { above, below } = asked;
  const near = above || below ? { above, below } : script.near ? { above: asked.siblings.slice(0, 1), below: asked.siblings.slice(1, 3) } : {};
  const has = new Set(claims.map((claim) => claim.id));
  const paragraphs = asked.written
    ? script.paragraphs.filter(([, , text]) => [...text.matchAll(/\[\^([^\]\s]+)\]/g)].every(([, id]) => has.has(id!))).map(([at, by, text], i) => ({
        id: `p${String(i + 1).padStart(10, '0')}`,
        facet: facet(at),
        by,
        text,
      }))
    : [];
  const marks = { confirmed: 0, single: 0, disputed: 0, wrong: 0, opinion: 0 };
  for (const claim of claims) marks[claim.mark as keyof typeof marks]++;
  const seed = Number(asked.id.slice(1)), uses = usesOf();
  return {
    id: asked.id,
    name: asked.name,
    ...(asked.written ? { line: script.line } : {}),
    items: sources.length,
    written: asked.written,
    starred: seed % 7 === 0,
    marks,
    updated_at: asked.updated_at,
    path: asked.path,
    ...near,
    ...(script.aliases ? { aliases: [...script.aliases] } : {}),
    ...(past.length ? { past } : {}),
    ...(timeline.length ? { timeline } : {}),
    facets: script.facets.map((name, i) => ({ id: facet(i), name, updated_at: asked.updated_at, ...(script.lines?.[i] ? { line: script.lines[i] } : {}) })),
    sources,
    voices: sources.length,
    claims,
    paragraphs,
    // 后台一个都没有时不写这一栏
    ...(uses.length ? { uses } : {}),
    gaps: asked.written ? script.gaps.map((gap, i) => ({ id: `g000000000${i + 1}`, ...gap })) : [],
    related: asked.siblings.slice(0, 2).map((topic, i) => ({ topic, why: i ? '说的是同一套器具' : '水温那一段单独讲得更细', by: 'ai' })),
    history: asked.written
      ? [
          { turn: 'r0000000003', at: asked.updated_at, text: '补充「时间」；「发酸先把豆子磨细一点」新增一条来源' },
          { turn: 'r0000000002', at: '2026-11-20T02:31:00Z', text: '补充 1 条查证来源' },
          { turn: 'r0000000001', at: '2026-11-02T03:40:00Z', text: '按 3 条收藏整理出正文' },
        ]
      : [],
    edited_fields: [],
    ...(seed % 5 === 3 ? { trouble: '正文未通过核对，稍后自动重试' } : {}),
  };
}

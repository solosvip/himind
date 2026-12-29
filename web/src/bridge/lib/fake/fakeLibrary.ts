// 假外框的知识库条目：照后台回的样子编（样例在 app/Tests/Samples/knowledge/ 的 directions、entries、entry）。
// 第几条是照号算出来的，编多少条都一样快；每个方向默认几十条，页面地址写 ?kbentries=30000 就每个方向编三万条，?kbentries=0 看空着的样子。
import type { WireItem } from '../protocol';
import { KNOWLEDGE_CHANGE_PATH, KNOWLEDGE_DIRECTIONS_PATH, KNOWLEDGE_ENTRIES_PATH, KNOWLEDGE_ENTRY_PATH } from '../knowledge/api';
import type { IdeaState } from '../knowledge/entry';
import { dueText, ideaAt, inOrder, markedIdea, type FakeIdea } from './fakeIdeas';
import { topicNamed } from './fakeKnowledgeNames';
import {
  AUTHORS, CLAIMS, directionRef as ref, DIRECTIONS, GROUPS, LINES, LONG_QUOTE, PROMPTS, TITLES, TOPICS, type FakeDirection as Direction, type FakeUse,
} from './fakeLibraryWords';
import { picture } from './pictures';

const NOW = Date.parse('2026-12-23T09:00:00Z');
const USUAL: Record<FakeUse, number> = { look: 64, copy: 48, read: 18, pick: 24, open: 36 };
const KINDS = ['做法', '事实', '数据', '观点'] as const;
/** 提示词配图的几种长宽 */
const SHAPES = [[720, 1280], [1280, 720], [1000, 1000], [960, 1200], [1280, 854]] as const;


const asked = () => new URLSearchParams(globalThis.location?.search ?? '').get('kbentries');
export const countOf = (use: FakeUse, many = asked()) => (many === null ? USUAL[use] : Math.max(0, Number(many) || 0));
const pick = <T,>(list: readonly T[], n: number): T => list[n % list.length]!;
const idOf = (d: Direction, i: number) => `e${d.id.slice(-1)}${String(i).padStart(9, '0')}`;
const pad = (n: number) => String(n).padStart(10, '0');
/** 一个方向的第 i 条叫什么：别的几份编的数据提到条目，都拿这里真有的（点得开） */
export const entryAt = (d: Direction, i: number) => ({ id: idOf(d, i), title: pick(TITLES[d.use], i) });
export const lookEntry = (i: number) => entryAt(DIRECTIONS[0]!, i);
const at = (i: number) => new Date(NOW - i * 37 * 60000).toISOString().replace('.000', '');

/** 纯白的一张、很花的一张：看白线和勾选在上面看不看得清 */
const flat = (body: string, w: number, h: number) =>
  `data:image/svg+xml;utf8,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}">${body}</svg>`)}`;
const white = (w: number, h: number) => flat(`<rect width="${w}" height="${h}" fill="white"/>`, w, h); // 样式例外：假外框编的图片内容
const busy = (w: number, h: number) =>
  flat(
    Array.from({ length: 180 }, (_, n) => {
      const fill = `hsl(${(n * 67) % 360} 90% ${30 + ((n * 13) % 50)}%)`; // 样式例外：假外框编的图片内容
      return `<rect x="${(n * 131) % w}" y="${(n * 89) % h}" width="${w / 7}" height="${h / 11}" fill="${fill}"/>`;
    }).join(''),
    w,
    h,
  );

/** 第 i 条是哪条收藏来的：用得上假外框现有的收藏就用它（点得开），每十七条有一条原文已删 */
function itemOf(seed: number, items: readonly WireItem[]) {
  const held = items.length ? items[seed % items.length]! : null;
  const source = held?.source ?? pick(['x', 'wechat', 'xhs', 'reddit', 'web'], seed);
  const gone = seed % 17 === 5;
  const sourceId = `sample-${(seed % 997) + 1}`;
  // 每 100 个看到的人 0.3 到 2.8 个存，挨着的几条高低错开
  const views = 1200 + ((seed * 977) % 90000);
  const rate = 0.3 + ((seed * 37) % 26) / 10;
  return {
    key: `${source}/${sourceId}`,
    ...(gone || !held ? {} : { id: held.id }),
    source,
    source_id: sourceId,
    author: held?.author_name ?? pick(AUTHORS, seed),
    title: (held?.article?.title ?? held?.note?.title ?? held?.lead ?? pick(TITLES.look, seed)).slice(0, 80),
    saved_at: held?.saved_at ?? at(seed % 400),
    url: held?.url ?? 'https://example.com/sample',
    state: gone ? 'deleted' : 'here',
    stats: { views, saves: Math.round((views * rate) / 100) },
  };
}

/**
 * 原话换个样子看，写在页面地址里（条目页、主题页都照它）：
 * long 是比那一句还长、一行写不下，真收藏里的多半这样；real、old 见 fakeKnowledgeTopic.ts
 */
export const quotesAsked = () => new URLSearchParams(globalThis.location?.search ?? '').get('kbquotes');

/** 原话照那条收藏里现成的一句（点来源回去能标亮） */
const quoteOf = (seed: number, items: readonly WireItem[]) => {
  if (quotesAsked() === 'long') return LONG_QUOTE;
  const lead = items.length ? items[seed % items.length]!.lead : '';
  const first = lead.split(/[\n。！？!?]/).find((part) => part.trim().length >= 6);
  return (first ?? pick(CLAIMS, seed)).trim().slice(0, 60);
};

function claimsOf(d: Direction, i: number) {
  return Array.from({ length: 1 + ((i * 3) % 4) }, (_, k) => {
    const n = i * 5 + k;
    const state = n % 11 === 3 ? 'waiting' : n % 13 === 4 ? 'pending' : 'settled';
    const t = (i + (k > 1 ? 1 : 0)) % TOPICS.length;
    return {
      id: `c${d.id.slice(-1)}${pad(n).slice(1)}`,
      text: pick(CLAIMS, n),
      kind: pick(KINDS, n),
      from: pick(['self', 'author', 'relayed'] as const, n),
      state,
      ...(state === 'settled' ? { topic: topicAt(t) } : {}),
    };
  });
}

const topicAt = (t: number) => topicNamed(TOPICS[t]!);
/** 第 i 条知识点长进了哪几个主题 */
export const topicsOf = (d: Direction, i: number) =>
  [...new Map(claimsOf(d, i).flatMap((one) => (one.topic ? [[one.topic.id, one.topic]] : []))).values()];

/** 这扇窗口里用户改过的：标星、改字、选题写没写过、移出知识库 */
interface Mine {
  starred?: boolean;
  edited?: Record<string, string>;
  idea?: FakeIdea;
  removed?: boolean;
}
const changes = new Map<string, Mine>();
/** 已经移出知识库的 */
export const isRemoved = (id: string) => !!changes.get(id)?.removed;
/** 每一回改的是哪一条、改之前是什么样：撤销换回去 */
const turns = new Map<string, { id: string; was: Mine }>();

const pickDirection = DIRECTIONS.find((d) => d.use === 'pick')!;
const ideaNow = (i: number): FakeIdea => changes.get(idOf(pickDirection, i))?.idea ?? ideaAt(i);
function allIdeas(): readonly { i: number; idea: FakeIdea }[] {
  const mine = new Map([...changes].flatMap(([id, one]) => (id.startsWith(idOf(pickDirection, 0).slice(0, 2)) ? [[Number(id.slice(2)), one] as const] : [])));
  return Array.from({ length: countOf('pick') }, (_, i) => ({ i, idea: mine.get(i)?.idea ?? ideaAt(i) })).filter(({ i }) => !mine.get(i)?.removed);
}

/** 选题三种各几个 */
export function ideaCounts(): Record<IdeaState, number> {
  const counts = { unwritten: 0, written: 0, passed: 0 };
  for (const { idea } of allIdeas()) counts[idea.state] += 1;
  return counts;
}

/** 头一组的头两张：垫着全白的图、很花的图 */
const [WHITE, BUSY] = [0, GROUPS.copy!.length];
/** 哪几条是视频提示词（带时长和切点）。那两张也带上：图再亮再花，底下的刻度看不看得清才看得出来 */
const filmed = (i: number) => (i === WHITE || i === BUSY || i % PROMPTS.length === 1 ? { seconds: 15, cuts: [4, 9] } : {});

/** 一个方向的第 i 条。知识点是两三条一条收藏，别的一条一条收藏 */
function row(d: Direction, i: number, items: readonly WireItem[]) {
  const seed = d.use === 'look' ? Math.floor(i / 2) * 3 + 1 : i * 3 + Number(d.id.slice(-1));
  const group = 'group' in d ? GROUPS[d.use]![i % GROUPS[d.use]!.length]! : undefined;
  const long = PROMPTS[i % PROMPTS.length]!;
  const [w, h] = pick(SHAPES, i);
  const cover = d.use === 'copy' && i % 3 !== 2 ? (i === WHITE ? white(w, h) : i === BUSY ? busy(w, h) : picture(i, w, h)) : undefined;
  const title = pick(TITLES[d.use], i);
  const fields = {
    look: [],
    copy: [{ name: '用途', text: group }, ...(i % 2 ? [{ name: '适用模型', text: pick(['图像模型', '视频模型', '对话模型'], i) }] : [])],
    read: [{ name: '内容类型', text: group }],
    pick: [{ name: '目标读者', text: pick(['早上赶时间的人', '第一次养植物的人', '周末自己修车的人'], i) }, { name: '时效', text: dueText(i) }],
    open: [{ name: '用途', text: group }, { name: '价格', text: pick(['免费', '买断', '按月'], i) }],
  }[d.use];
  const take = {
    look: undefined,
    copy: { text: long.slice(0, 300), more: long.length > 300, ...filmed(i) },
    read: { text: `${quoteOf(seed, items)}` },
    pick: undefined,
    open: { url: `https://example.com/tool-${i % 40}` },
  }[d.use];
  const claims = d.use === 'look' ? claimsOf(d, i) : undefined;
  // 提示词、工具的头两条也连着主题（条目页左边的「相关主题」）：第一条两个，第二条一个
  const linked = d.use === 'copy' || d.use === 'open' ? [0, 1].slice(0, Math.max(0, 2 - i)).map(topicAt) : [];
  const mine = changes.get(idOf(d, i));
  return {
    id: idOf(d, i),
    title,
    summary: pick(LINES, i),
    fields,
    ...(take ? { take } : {}),
    ...(cover ? { cover, cover_size: [w, h] } : {}),
    item: itemOf(seed, items),
    made_at: at(i),
    updated_at: at(i),
    edited: !!mine?.edited,
    starred: mine?.starred ?? i % 9 === 4,
    outdated: i % 23 === 7,
    topics: claims ? topicsOf(d, i) : linked,
    ...(claims ? { claims } : {}),
    ...(d.use === 'pick' ? { idea: ideaNow(i) } : {}),
    ...mine?.edited,
  };
}

function list(d: Direction, offset: number, limit: number, group: string | null, state: IdeaState | null, items: readonly WireItem[]) {
  if (d.use === 'pick' && state) {
    const all = inOrder(state, allIdeas());
    return { direction: ref(d), total: all.length, offset, rows: all.slice(offset, offset + limit).map(({ i }) => row(d, i, items)) };
  }
  const total = countOf(d.use);
  const names = 'group' in d ? GROUPS[d.use]! : [];
  const g = group === null ? -1 : names.indexOf(group);
  const size = (k: number) => Math.max(0, Math.ceil((total - k) / names.length));
  const many = g < 0 ? total : size(g);
  const length = Math.max(0, Math.min(limit, many - offset));
  const indexes = Array.from({ length }, (_, k) => (g < 0 ? offset + k : g + (offset + k) * names.length));
  return {
    direction: ref(d),
    total: many,
    offset,
    ...(names.length ? { groups: names.map((name, k) => ({ name, entries: size(k) })).filter((one) => one.entries) } : {}),
    rows: indexes.map((i) => row(d, i, items)),
  };
}

const BODY: Record<FakeUse, string> = {
  look: '',
  copy: '## 适用模型\n\n能看长说明的对话模型。\n\n## 需替换的内容\n\n方括号里的那几处换成自己的。\n\n## 使用步骤\n\n1. 把手上的东西列出来\n2. 整段贴进去\n3. 照回话里的表做\n\n## 亮点\n\n先说清楚限制，再让它排。',
  read: [
    '## 写法\n\n开头一句就把结果摆出来，中间只放一张表，结尾只留一个动作。',
    '## 有依据的原因\n\n读者两秒就知道值不值得看下去。',
    '## 推测的原因\n\n表比段落好抄，抄得走就愿意存。',
    '## 模板\n\n```\n【结果】，只要【时间】。\n\n| 东西 | 多少 |\n\n今天就做【一个动作】。\n```',
    '## 不宜照搬\n\n没有数字的题目撑不起一张表。',
  ].join('\n\n'),
  pick: '## 灵感来源\n\n这条收藏下面好几个人在问同一件事。\n\n## 新角度\n\n别人讲怎么做得好，这篇讲怎么做得快。\n\n## 准备工作\n\n掐一次表，记下每一步用了多久。\n\n## 开头示例\n\n早上只有五分钟，也能喝到一杯不酸的。',
  open: '## 适用场景\n\n一只手拿着壶，腾不出手记时间的时候。\n\n## 上手步骤\n\n打开网页，点开始，照常冲。\n\n## 使用条件\n\n手机或电脑上有浏览器。\n\n## 缺点\n\n记录只存在本机，换一台就没有了。',
};

/** 和后台拆出来的一样：提示词全文在「提示词」那一栏的代码块里，写作方法的头一栏是第一句原话 */
function bodyOf(use: FakeUse, text: string, quote: string): string {
  if (use === 'copy') return `## 提示词\n\n\`\`\`\n${text}\n\`\`\`\n\n${BODY.copy}`;
  return use === 'read' ? `## 第一句\n\n> ${quote}\n\n${BODY.read}` : BODY[use];
}

/** 号对应哪个方向的第几条；不是编出来的号回 null */
function placeOf(id: string): { d: Direction; i: number } | null {
  const d = DIRECTIONS.find((one) => one.id.endsWith(id.slice(1, 2)));
  const i = Number(id.slice(2));
  return d && Number.isInteger(i) && i < countOf(d.use) && id === idOf(d, i) && !changes.get(id)?.removed ? { d, i } : null;
}

/** 改一个条目，或者撤回一回；不是条目回 null（那是树上的东西） */
function change(body: string | undefined, changed?: () => void): { status: number; body: unknown } | null {
  const want = JSON.parse(body ?? '{}') as {
    op?: string; id?: string; field?: string; text?: string; on?: boolean; state?: IdeaState; url?: string; turn?: string;
  };
  const back = want.op === 'undo' ? turns.get(want.turn ?? '') : undefined;
  const id = back?.id ?? want.id;
  const at = id ? placeOf(id) : null;
  if (!id || (!at && !back)) return null;
  const mine = changes.get(id) ?? {};
  let next: Mine;
  if (back) next = back.was;
  else if (want.op === 'star') next = { ...mine, starred: !!want.on };
  else if (want.op === 'edit') next = { ...mine, edited: { ...mine.edited, [want.field ?? '']: want.text ?? '' } };
  else if (want.op === 'remove') next = { ...mine, removed: true };
  else if (want.op === 'status' && at!.d === pickDirection) {
    const idea = markedIdea(ideaNow(at!.i), want.state!, want.url);
    if (!idea) return { status: 400, body: { error: '这不是一个网址' } };
    next = { ...mine, idea };
  } else return null;
  const turn = `r7${String(turns.size + 1).padStart(9, '0')}`;
  turns.set(turn, { id, was: mine });
  changes.set(id, next);
  // 选题那三个数、那条收藏拆出了什么也变了：和后台一样说一声
  if (back || want.op === 'status' || want.op === 'remove') changed?.();
  return { status: 200, body: { turn, topics: [] } };
}

function page(id: string, items: readonly WireItem[]) {
  const found = placeOf(id);
  if (!found) return null;
  const { d, i } = found;
  const head = row(d, i, items);
  const quote = quoteOf(d.use === 'look' ? Math.floor(i / 2) * 3 + 1 : i * 3 + Number(d.id.slice(-1)), items);
  const said = (head.claims ?? []).map((one, k) => ({
    ...one,
    quotes: [{ text: quote, state: k === 1 ? 'changed' : 'found', ...(k === 1 ? { now: `${quote}（后来改过）` } : {}) }],
    ...(one.state === 'settled' ? { settled: { claim: `s${pad(i * 4 + k)}`, relation: 'same' } } : {}),
    ...(one.state === 'waiting' ? { waiting: 'w0000000001' } : {}),
  }));
  const full = d.use === 'copy' ? { text: PROMPTS[i % PROMPTS.length]!, ...filmed(i) } : head.take;
  const other = DIRECTIONS.filter((one) => one !== d && i < countOf(one.use)).slice(0, 2);
  return {
    ...head,
    ...(full ? { take: full } : {}),
    direction: ref(d),
    body: bodyOf(d.use, full?.text ?? '', quote),
    quotes: d.use === 'look' ? [] : [{ text: quote, state: 'found' }],
    claims: said,
    made: { direction_version: 'a1b2c3d4e5f6', current: !head.outdated, model: '示例模型', at: head.made_at },
    edited_fields: [],
    siblings: other.map((one) => ({ id: idOf(one, i), title: pick(TITLES[one.use], i), direction: ref(one) })),
    near: [1, 2, 3]
      .filter((k) => i + k < countOf(d.use))
      .map((k) => ({ id: idOf(d, i + k), title: pick(TITLES[d.use], i + k), direction: ref(d), item: row(d, i + k, items).item })),
  };
}

export function answerLibrary(
  method: string,
  path: string,
  query: URLSearchParams,
  items: readonly WireItem[] = [],
  sent?: string,
  /** 知识库变了，说一声 */
  changed?: () => void,
): { status: number; body: unknown } | null {
  if (method === 'POST' && path === KNOWLEDGE_CHANGE_PATH) return change(sent, changed);
  if (method !== 'GET') return null;
  if (path === KNOWLEDGE_DIRECTIONS_PATH) {
    const directions = DIRECTIONS.map((d) => ({
      ...ref(d), when: '', use: d.use, ...('group' in d ? { group: d.group } : {}), on: true, preset: true, settles: d.settles, builtin: !('own' in d),
      ...('onTree' in d ? { label: d.label } : {}), version: 'a1b2c3d4e5f6', body: '', entries: countOf(d.use), outdated: 0,
      ...(d.use === 'pick' ? { ideas: ideaCounts() } : {}),
    }));
    return { status: 200, body: { directions, words: [] } };
  }
  if (path === KNOWLEDGE_ENTRIES_PATH) {
    const d = DIRECTIONS.find((one) => one.id === query.get('direction'));
    if (!d) return { status: 404, body: { error: '找不到这个拆解方向，可能已被删除' } };
    const state = query.get('state') as IdeaState | null;
    return { status: 200, body: list(d, Number(query.get('offset') ?? 0), Number(query.get('limit') ?? 50), query.get('group'), state, items) };
  }
  if (path !== KNOWLEDGE_ENTRY_PATH) return null;
  const found = page(query.get('id') ?? '', items);
  return found ? { status: 200, body: found } : { status: 404, body: { error: '找不到这个条目，可能已从知识库移除' } };
}

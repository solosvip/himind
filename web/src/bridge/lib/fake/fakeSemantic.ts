// 假外框的按意思搜（搜索第 05 张，后台的 SemanticAPI，app/Sources/Agent/Semantic/SemanticSearch.swift）：不算向量，
// 照「打的字里有几个字在这一条里」排——中文一个字一个字算、英文一个词一个词算，对上的多的在前，一样多的新的在前，一个都对不上的不出；
// 来源、分类、作者、收藏时间照列表的规矩过一遍（借 fakePages 的），废纸篓里的不出。正文里一字不差有整句的是 exact。
// 够不够像（真后台照分数划线）：没有整句对上的、最多的也对不上一半的字，照列、写 near；一个字都对不上，写 looked（范围里有字的几条、没字的几条）。
// 没打开语义搜索（本地模型那一行没下好、没开）：只回关键词搜到的（同 fakePages，从新到旧），和后台一样；打的是一句话时（搜索第 10 张）
// 再拆成两个字一截去找，对上两截以上的照对上几截排，带着对上的那句（fakeSnippet）；不到一半的写 near。
// 模型不在内存里（running 是 false）、没带 wait：回 preparing，并把它「加载」起来（running 变 true）；带 wait 的照常搜。
// 检查经 fakeLocal 的 searchPauses 假装内存不够：回 preparing 的那一回带 paused（谁停下让路，本地模型统一管理第 04 张）。
// 开没开、模型在不在内存里照 fakeLocal.ts 记的（本地模型那一页摆布的也是它）；检查经它的 holdPrepare 让带 wait 的那一回先停住（gate）。
// 搜图片、视频（搜索第 07 张，what=image|video|all）：也照字排，只是搜图片只出列表那一行有图（动图算图）的、搜视频只出有视频的，
// 命中的是那一行里这种的最后一张（tile，不是第一张：检查看得出框的是哪一格），视频是第 64 秒；名字照假详情的编号（fakeDetail.ts：第几张就是几号）。
// 面板的数（SEMANTIC_MEDIA_PATH）：范围里一行有图、有视频的各几条，没有还在算的；检查经 fakeLocal 的 mediaCounts 换成别的数（看灰着、「还在算」），
// 写 'failed' 是数不出来（回 500）。
// 检查要命中评论、引用里的图（行里没有的）：经 fakeLocal 的 mediaHits 给某几条指定命中的是哪个文件（照样要字对得上才出；搜图片只认指定成图片的，搜视频只认视频的）。
import { ITEMS_PATH, type WireItem } from '../protocol';
import { SEMANTIC_MEDIA_PATH, SEMANTIC_PATH } from '../semanticProtocol';
import type { LocalModel } from '../localProtocol';
import { answerList, type FakeReply } from './fakePages';
import { fakeSnippet } from './fakeSnippet';

const MAX = 200;
/** 假的视频都命中第 64 秒（1:04） */
export const FAKE_SECOND = 64;

type ModelState = Pick<LocalModel, 'state' | 'on' | 'running'>;
type Counts = { images: number; videos: number; waitingImages: number; waitingVideos: number };
/** 检查换的数：照写的回，没写的照收藏数；'failed' 是数不出来 */
export type FakeCounts = Partial<Counts> | 'failed' | null;
type Tile = NonNullable<WireItem['media']>[number];
/** 检查指定的命中：编号 → 后台 hit.media 那样写的 */
export type FakeHits = Readonly<Record<number, Record<string, unknown>>>;

/** 按意思搜的那个接口：gate.hold 开着时，带 wait 的那一回（等模型加载好再搜）先停住，检查看完「正在准备语义搜索」再 gate.release() 放行（不靠几百毫秒的空当） */
export function fakeSemanticSearch(model: () => ModelState, counts: () => FakeCounts = () => null, hits: () => FakeHits = () => ({}),
  pauses: () => string | null = () => null) {
  const held: Array<() => void> = [];
  const gate = {
    hold: false,
    release() {
      gate.hold = false;
      for (const go of held.splice(0)) go();
    },
  };
  function answer(method: string, params: URLSearchParams, items: readonly WireItem[], path = SEMANTIC_PATH): FakeReply | Promise<FakeReply> {
    if (method !== 'GET') return { status: 405, body: { error: `${path} 只收 GET` } };
    if (path === SEMANTIC_MEDIA_PATH) return answerCounts(items, params, counts());
    const now = () => answerSemantic(items, params, model(), hits(), pauses());
    return params.get('wait') === '1' && gate.hold ? new Promise((resolve) => held.push(() => resolve(now()))) : now();
  }
  return { gate, answer };
}

/** 照列表的规矩过一遍范围（来源、分类、作者、收藏时间、q），废纸篓里的不出 */
function inScope(items: readonly WireItem[], params: URLSearchParams, more: Record<string, string>): WireItem[] {
  const asked = new URLSearchParams(params);
  for (const key of ['q', 'comments', 'wait', 'what']) asked.delete(key);
  for (const [key, value] of Object.entries(more)) asked.set(key, value);
  const reply = answerList(items, ITEMS_PATH, asked);
  return (reply?.status === 200 ? (reply.body as { items: WireItem[] }).items : []) as WireItem[];
}

const isPicture = (tile: Tile) => tile.kind !== 'video';
const isVideo = (tile: Tile) => tile.kind === 'video';

function answerCounts(items: readonly WireItem[], params: URLSearchParams, override: FakeCounts): FakeReply {
  if (override === 'failed') return { status: 500, body: { error: '数不出来' } };
  const scoped = inScope(items, params, { limit: '3000' });
  const having = (which: (tile: Tile) => boolean) => scoped.filter((item) => (item.media ?? []).some(which)).length;
  const counts = { images: having(isPicture), videos: having(isVideo), waitingImages: 0, waitingVideos: 0, ...override };
  return { status: 200, body: { images: counts.images, videos: counts.videos, waiting_images: counts.waitingImages, waiting_videos: counts.waitingVideos } };
}

/** 这一行里这一种的最后一张（只看列表画的前四张） */
function hitOf(item: WireItem, what: string | null) {
  const tiles = (item.media ?? []).slice(0, 4);
  const fits = what === 'image' ? isPicture : what === 'video' ? isVideo : what === 'all' ? () => true : null;
  const tile = fits ? tiles.findLastIndex(fits) : -1;
  const one = tiles[tile];
  if (!one) return null;
  const video = one.kind === 'video';
  const name = `${tile + 1}.${one.kind === 'image' ? 'webp' : 'mp4'}`;
  return { kind: video || one.kind === 'clip' ? 'video' : 'image', name, comment: false, tile, ...(video ? { second: FAKE_SECOND } : {}), ...(one.thumb ? { thumb: one.thumb } : {}) };
}

export function answerSemantic(items: readonly WireItem[], params: URLSearchParams, model: ModelState, hits: FakeHits = {}, paused: string | null = null): FakeReply {
  const q = (params.get('q') ?? '').trim();
  if (!q) return { status: 400, body: { error: 'q 要写搜什么' } };
  const what = params.get('what');
  if (what !== null && !['text', 'image', 'video', 'all'].includes(what)) return { status: 400, body: { error: 'what 只能是 text、image、video、all' } };
  const pictures = what === 'image' || what === 'video';
  const scoped = (more: Record<string, string>) => inScope(items, params, more);
  const exact = pictures ? [] : scoped({ q, limit: String(MAX) });
  const usable = model.state === 'ready' && model.on;
  if (!usable) {
    const asked = pictures || exact.length > 0 ? [] : byPieces(q, scoped({ limit: '3000' }));
    const near = asked.length > 0 && asked[0]!.share < 0.5;
    const found = asked.map(({ item }) => ({ item, hit: { id: item.id, part: 'body', text: item.snippet, exact: false } }));
    return { status: 200, body: { ...(near ? { near } : {}), ...results([...exact.map((item) => ({ item, hit: { id: item.id, exact: true } })), ...found]) } };
  }
  if (!model.running && params.get('wait') !== '1') {
    model.running = true;
    return { status: 200, body: { preparing: true, ...(paused ? { paused } : {}), items: [], hits: [] } };
  }
  const mediaOf = (item: WireItem) => {
    const set = hits[item.id];
    return set && (what === 'all' || set.kind === (what === 'video' ? 'video' : 'image')) ? set : hitOf(item, what);
  };
  const terms = [...new Set(q.toLowerCase().match(/[a-z0-9]+|[^\s\p{P}a-z0-9]/gu) ?? [])];
  const all = scoped({ limit: '3000' });
  const scored = all
    .map((item) => {
      const text = `${item.lead}\n${item.author_name ?? ''}`.toLowerCase();
      return { item, score: terms.filter((term) => text.includes(term)).length };
    })
    .filter((one) => one.score > 0 && (!pictures || mediaOf(one.item) !== null))
    .sort((a, b) => b.score - a.score || Date.parse(b.item.saved_at) - Date.parse(a.item.saved_at) || b.item.id - a.item.id)
    .slice(0, MAX);
  const exactIds = new Set(exact.map((item) => item.id));
  const best = scored[0]?.score ?? 0;
  const written = all.filter((item) => item.lead.trim() !== '').length;
  const near = !pictures && best > 0 && !exact.length && best * 2 < terms.length;
  return {
    status: 200,
    body: {
      ...(near ? { near } : {}),
      ...(pictures || best > 0 ? {} : { looked: { items: written, left: all.length - written } }),
      ...results(
        scored.map(({ item }) => {
          const media = what === null || what === 'text' ? null : mediaOf(item);
          const said = pictures ? {} : { part: 'body', text: item.lead };
          return { item, hit: { id: item.id, ...said, exact: exactIds.has(item.id), ...(media ? { media } : {}) } };
        }),
      ),
    },
  };
}

/** 一句话拆成两个字一截去找：对上几成，从多到少；不到五截的不是一句话，不找 */
function byPieces(q: string, items: readonly (WireItem & { search_text?: string })[]) {
  const pieces = [...new Set((q.toLowerCase().match(/\p{Script=Han}+|[a-z0-9]+/gu) ?? []).flatMap((run) =>
    /^[a-z0-9]/.test(run) || run.length === 1 ? [run] : Array.from({ length: run.length - 1 }, (_, at) => run.slice(at, at + 2))))];
  if (pieces.length < 5) return [];
  return items.flatMap((item) => {
    const text = `${item.lead}\n${item.search_text ?? ''}`, hits = pieces.filter((piece) => text.toLowerCase().includes(piece));
    if (hits.length < 2) return [];
    return [{ item: { ...item, snippet: fakeSnippet(text, hits, new Set([item.lead])) ?? item.lead }, share: hits.length / pieces.length }];
  }).sort((a, b) => b.share - a.share).slice(0, MAX);
}

function results(rows: { item: WireItem; hit: Record<string, unknown> }[]) {
  return { preparing: false, items: rows.map((one) => one.item), hits: rows.map((one) => one.hit) };
}

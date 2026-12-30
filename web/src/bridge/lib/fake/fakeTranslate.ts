// 假外框照后台的样子翻译（app/Sources/Agent/Library/Library+Translate.swift，第 1 段第 23 张工单）：
// 只有检查经 setDetail 编的详情能翻（编的时候给要出「翻译」的那几条写 translatable: true；新原型的编造数据没有语言标记，都不出）。
// 点「翻译」以后、回话那一刻（pace 放行以后）把这一回要翻的每条在前面加「译文：」存下来，之后回详情时补上 translation；
// 翻了第一条的，列表那一行换成译文、标「译」。和真后台一样翻完才存：还在翻的时候详情重要一回，拿到的还是原文
// （待定 88：原来一点就存、只压着回话，这期间后台推来「这条变了」，详情就成了「翻好了」，检查再也等不到「正在翻译」）。
// 「外文翻译」没分模型（__fakeShell.ai.uses.translate 空着）回 428；translate.fail 写了就回 502 说它；过一会儿才回
// （要看「正在翻译」：pace.ts 的 translate 停住，看完放开）。
// 翻好一段换一段：停住的时候 translate.advance(哪一条, 翻好几段) 当后台又翻好了几段——详情里翻好的段换上中文、带着翻到几成（progress），
// 说一声这一条变了；停住时写上 fail 再放开就是断在半路，翻好的留着，再翻只剩后面的。
// 后台自己翻（待定第 274 张）：translate.auto(哪一条, { phase, problem, translating }) 摆出排着等、正轮到它、没翻成的样子；手动翻好正文就不再写。
import { commentIdsOf, NO_MODEL_STATUS, TRANSLATE_MAIN, TRANSLATE_PATH } from '../translateProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { pause } from './pace';

export { fakeAutoTranslate } from './fakeAutoTranslate';

export interface FakeTranslateControls {
  /** 写了就当模型那边没成，502 回这句 */
  fail: string | null;
  /** 问过模型几回（都翻过了不问） */
  asked: number;
  /** 收到的每一回要翻哪些（part，照先后；评论区「全部翻译」几条一组看它） */
  parts: string[];
  /** 正文翻好了前几段（长文的标题也算一段；连推文串、作者补充一起从上往下数） */
  advance(item: number, pieces: number): void;
  /** 后台自己翻到这一条的样子：排着、正轮到它（translating 是在翻的评论）、没翻成；null 是没有这回事 */
  auto(item: number, state: { phase: 'waiting' | 'running' | 'failed'; problem?: string; translating?: string[] } | null): void;
  /** 译文写成什么（平常是前面加「译文：」）；中文比外文短，看换字以后正在读的那行挪没挪时换成短的 */
  say: ((text: string) => string) | null;
}

interface WirePost {
  id: string;
  text: string;
  translatable?: boolean;
  translation?: unknown;
  quote?: WirePost[];
  article?: { title: string; blocks: { kind: string; text?: string }[] };
}

interface WireComment {
  post: WirePost;
  by_author: boolean;
  replies: WireComment[];
}

interface WireDetail {
  root: WirePost;
  thread: WirePost[];
  comments: WireComment[];
}

const WORDS = ['paragraph', 'heading', 'bullet', 'numbered', 'quote', 'markdown'];
const everyone = (list: WireComment[]): WireComment[] => list.flatMap((one) => [one, ...everyone(one.replies)]);

export function fakeTranslate(state: { items(): WireItem[]; setItems(items: WireItem[]): void; model(): string | undefined; changed(ids: number[]): void }) {
  const done = new Map<string, unknown>();
  const key = (item: number, post: string) => `${item}/${post}`;
  /** 正文翻到一半的：翻好了几段、还在不在翻 */
  const halves = new Map<number, { pieces: number; running: boolean }>();
  const autos = new Map<number, { phase: string; problem?: string; translating?: string[] }>();
  const controls: FakeTranslateControls = {
    fail: null,
    asked: 0,
    parts: [],
    say: null,
    advance(item, pieces) {
      halves.set(item, { pieces, running: true });
      state.changed([item]);
    },
    auto(item, now) {
      if (now) autos.set(item, now);
      else autos.delete(item);
      state.changed([item]);
    },
  };

  /** 这一回要翻的：main 是第一条、推文串、作者补充（连它们引用的），别的是那一条评论（连它引用的）；没有这条评论是 null */
  const posts = (detail: WireDetail, part: string): WirePost[] | null => {
    const mine = (post: WirePost) => [post, ...(post.quote ?? [])];
    if (part === TRANSLATE_MAIN) {
      return [detail.root, ...detail.thread, ...everyone(detail.comments).filter((one) => one.by_author).map((one) => one.post)].flatMap(mine);
    }
    // 几条一组（评论区「全部翻译」）：每条照单独点那样，删了的跳过；和后台一样
    const several = commentIdsOf(part);
    if (several) return everyone(detail.comments).filter((one) => several.includes(one.post.id)).flatMap((one) => mine(one.post));
    const comment = everyone(detail.comments).find((one) => one.post.id === part);
    return comment ? mine(comment.post) : null;
  };

  /** 一段换成译文：标题、列表、引用的记号留在最前面，代码、表格、图不翻（和真模型照要求保留的一样） */
  const inChinese = (text: string) =>
    controls.say ? controls.say(text) : /^(```|\||!\[)/.test(text) ? text : text.replace(/^(#{1,6} |> |[-*] |\d+\. )?/, (mark) => `${mark}译文：`);

  const translationOf = ({ text, article }: WirePost) => {
    const blocks = article?.blocks.map((one) => (WORDS.includes(one.kind) && one.text ? inChinese(one.text) : null));
    return { text: `译文：${text}`, ...(article ? { article: { title: `译文：${article.title}`, blocks } } : {}) };
  };

  /** 要翻的每一段：哪条的、第几段（长文 0 是标题）、原文 */
  const pieces = (post: WirePost) =>
    post.article
      ? [post.article.title, ...post.article.blocks.map((one) => (WORDS.includes(one.kind) ? (one.text ?? '') : ''))]
          .flatMap((text, at) => (text ? [{ post, at, text }] : []))
      : [{ post, at: 0, text: post.text }];

  /** 翻到一半的那几条画成什么样、翻到几成；没在翻、没停在半路的是 null */
  function half(item: number, detail: WireDetail) {
    const now = halves.get(item);
    if (!now) return null;
    const all = (posts(detail, TRANSLATE_MAIN) ?? []).filter((one) => one.translatable === true && !done.has(key(item, one.id))).flatMap(pieces);
    const ready = all.slice(0, now.pieces);
    const chars = (list: typeof all) => list.reduce((sum, one) => sum + one.text.length, 0);
    const shown = new Map<string, unknown>();
    for (const { post } of ready) {
      const mine = new Set(ready.filter((one) => one.post === post).map((one) => one.at));
      const { article } = post;
      const blocks = article?.blocks.map((one, k) => (mine.has(k + 1) && one.text ? inChinese(one.text) : null));
      shown.set(post.id, {
        text: article ? post.text : `译文：${post.text}`,
        partial: pieces(post).length > mine.size || undefined,
        ...(article ? { article: { title: mine.has(0) ? `译文：${article.title}` : article.title, blocks } } : {}),
      });
    }
    return { shown, progress: { done: chars(ready), total: chars(all), pieces: all.length, running: now.running } };
  }

  /** 回给窗口的详情里补上翻过的 */
  function apply(item: number, detail: unknown): unknown {
    if (!detail || typeof detail !== 'object' || (done.size === 0 && !halves.has(item) && !autos.has(item))) return detail;
    const wire = detail as WireDetail;
    const now = half(item, wire);
    const post = (one: WirePost): WirePost => {
      const translation = done.get(key(item, one.id)) ?? now?.shown.get(one.id);
      return { ...one, ...(one.quote ? { quote: one.quote.map(post) } : {}), ...(translation ? { translation } : {}) };
    };
    const comment = (one: WireComment): WireComment => ({ ...one, post: post(one.post), replies: one.replies.map(comment) });
    const { translating, ...auto } = autos.get(item) ?? {};
    return {
      ...wire, root: post(wire.root), thread: wire.thread.map(post), comments: wire.comments.map(comment),
      ...(now ? { progress: now.progress } : {}), ...(autos.has(item) ? { auto } : {}), ...(translating ? { translating } : {}),
    };
  }

  /** 翻译那条路：回话（等一会儿），和这一条变了；不是这条路是 null */
  function answer(method: string, path: string, body: string | undefined, detailOf: (id: number) => unknown): Promise<FakeReply & { changed?: number[] }> | null {
    if (path !== TRANSLATE_PATH) return null;
    // 回话那一刻才定回什么（reply 那时才跑）
    const later = (reply: () => FakeReply & { changed?: number[] }) => pause('translate').then(reply);
    if (method !== 'POST') return Promise.resolve({ status: 405, body: { error: `${path} 不收 ${method}` } });
    let ask: { id?: unknown; part?: unknown };
    try {
      ask = JSON.parse(body ?? '');
    } catch {
      return Promise.resolve({ status: 400, body: { error: '正文不是合法的 JSON' } });
    }
    if (typeof ask.id !== 'number' || typeof ask.part !== 'string' || !ask.part) return Promise.resolve({ status: 400, body: { error: 'id、part 要写' } });
    const id = ask.id;
    controls.parts.push(ask.part);
    const detail = detailOf(id) as WireDetail | null;
    if (!detail) return Promise.resolve({ status: 404, body: { error: '此收藏不存在，可能已被删除' } });
    const wanted = posts(detail, ask.part);
    if (!wanted) return Promise.resolve({ status: 404, body: { error: '此评论不存在，可能已被删除' } });
    const missing = wanted.filter((one) => one.translatable === true && !done.has(key(id, one.id)));
    if (missing.length === 0) return Promise.resolve({ status: 200, body: apply(id, detail) });
    if (!state.model()) return Promise.resolve({ status: NO_MODEL_STATUS, body: { error: '尚未选择翻译模型，请在设置的「AI 功能」中选择' } });
    controls.asked += 1;
    const failing = controls.fail;
    return later(() => {
      const why = failing ?? controls.fail;
      const stopped = halves.get(id);
      if (why) {
        if (stopped) halves.set(id, { ...stopped, running: false });
        return { status: 502, body: { error: why }, ...(stopped ? { changed: [id] } : {}) };
      }
      halves.delete(id);
      if (ask.part === TRANSLATE_MAIN) autos.delete(id);
      missing.forEach((one) => done.set(key(id, one.id), translationOf(one)));
      const root = done.get(key(id, detail.root.id)) as { text: string; article?: { title: string; blocks: (string | null)[] } } | undefined;
      // 列表那一行换成译文：标题（推文是那一条），文章类的简介也换成翻过的几段（待定第 184 张，后台 RedditTranslation.summary）
      const translatedRow = (one: WireItem): WireItem => {
        if (!root) return one;
        // GitHub 项目：名字不翻，列表里那句话换成译文；写的是中文介绍那一句的（和原简介不一样）不换（后台 GitHubContents）
        if (one.source === 'github') {
          if (one.article?.summary !== detail.root.article?.title) return one;
          return { ...one, article: { ...one.article!, summary: root.article?.title ?? '' } };
        }
        const blocks = root.article?.blocks.filter((block): block is string => !!block) ?? [];
        // 文章类的那一行标题照 article.title 画：真后台那一行只有 lead（换成译文标题），假外框带着 article 的一起换
        const article = one.article && root.article
          ? { ...one.article, title: root.article.title, ...(blocks.length ? { summary: blocks.join(' ') } : {}) }
          : one.article;
        return { ...one, lead: root.article?.title ?? root.text, translated: true, ...(article ? { article } : {}) };
      };
      if (root) state.setItems(state.items().map((one) => (one.id === id ? translatedRow(one) : one)));
      return { status: 200, body: apply(id, detailOf(id)), changed: [id] };
    });
  }

  return { controls, apply, answer };
}

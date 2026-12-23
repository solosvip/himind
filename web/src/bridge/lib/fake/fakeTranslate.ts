// 假外框照后台的样子翻译（app/Sources/Agent/Library/Library+Translate.swift，第 1 段第 23 张工单）：
// 只有检查经 setDetail 编的详情能翻（编的时候给要出「翻译」的那几条写 translatable: true；新原型的编造数据没有语言标记，都不出）。
// 点「翻译」以后、回话那一刻（等过 wait、held 放开）把这一回要翻的每条在前面加「译文：」存下来，之后回详情时补上 translation；
// 翻了第一条的，列表那一行换成译文、标「译」。和真后台一样翻完才存：还在翻的时候详情重要一回，拿到的还是原文
// （待定 88：原来一点就存、只压着回话，这期间后台推来「这条变了」，详情就成了「翻好了」，检查再也等不到「正在翻译」）。
// 「外文翻译」没分模型（__fakeShell.ai.uses.translate 空着）回 428；translate.fail 写了就回 502 说它；translate.wait 毫秒以后才回；
// translate.held 是 true 时一直不回，改回 false 才回（看「正在翻译」时用，不用赶在它翻好之前）。
import { commentIdsOf, NO_MODEL_STATUS, TRANSLATE_MAIN, TRANSLATE_PATH } from '../translateProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

export interface FakeTranslateControls {
  /** 问模型要等多久（毫秒） */
  wait: number;
  /** true 时先不回，改回 false 才回 */
  held: boolean;
  /** 写了就当模型那边没成，502 回这句 */
  fail: string | null;
  /** 问过模型几回（都翻过了不问） */
  asked: number;
  /** 收到的每一回要翻哪些（part，照先后；评论区「全部翻译」几条一组看它） */
  parts: string[];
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

export function fakeTranslate(state: { items(): WireItem[]; setItems(items: WireItem[]): void; model(): string | undefined }) {
  const done = new Map<string, unknown>();
  const key = (item: number, post: string) => `${item}/${post}`;
  const controls: FakeTranslateControls = { wait: 300, held: false, fail: null, asked: 0, parts: [] };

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

  const translationOf = (post: WirePost) => ({
    text: `译文：${post.text}`,
    ...(post.article
      ? { article: { title: `译文：${post.article.title}`, blocks: post.article.blocks.map((one) => (WORDS.includes(one.kind) && one.text ? `译文：${one.text}` : null)) } }
      : {}),
  });

  /** 回给窗口的详情里补上翻过的 */
  function apply(item: number, detail: unknown): unknown {
    if (!detail || typeof detail !== 'object' || done.size === 0) return detail;
    const wire = detail as WireDetail;
    const post = (one: WirePost): WirePost => {
      const translation = done.get(key(item, one.id));
      return { ...one, ...(one.quote ? { quote: one.quote.map(post) } : {}), ...(translation ? { translation } : {}) };
    };
    const comment = (one: WireComment): WireComment => ({ ...one, post: post(one.post), replies: one.replies.map(comment) });
    return { ...wire, root: post(wire.root), thread: wire.thread.map(post), comments: wire.comments.map(comment) };
  }

  /** 翻译那条路：回话（等一会儿），和这一条变了；不是这条路是 null */
  function answer(method: string, path: string, body: string | undefined, detailOf: (id: number) => unknown): Promise<FakeReply & { changed?: number[] }> | null {
    if (path !== TRANSLATE_PATH) return null;
    // 回话那一刻才定回什么（reply 那时才跑）
    const later = (reply: () => FakeReply & { changed?: number[] }) => new Promise<FakeReply & { changed?: number[] }>((resolve) => {
      const go = () => (controls.held ? void setTimeout(go, 50) : resolve(reply()));
      setTimeout(go, controls.wait);
    });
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
    if (controls.fail) {
      const failed = { status: 502, body: { error: controls.fail } };
      return later(() => failed);
    }
    return later(() => {
      missing.forEach((one) => done.set(key(id, one.id), translationOf(one)));
      const root = done.get(key(id, detail.root.id)) as { text: string; article?: { title: string; blocks: (string | null)[] } } | undefined;
      // 列表那一行换成译文：标题（推文是那一条），文章类的简介也换成翻过的几段（待定第 184 张，后台 RedditTranslation.summary）
      const translatedRow = (one: WireItem): WireItem => {
        if (!root) return one;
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

// 假外框照后台的样子回作者那几条路（app/Sources/Agent/Window/AuthorRoutes.swift、Library/ItemAuthors.swift，第 14 张工单）：
// 全部作者（按作者编号合在一起数，名字、@名字、头像取最近存的那条）、资料卡（简介是新原型编的）、置顶。
// 拼音首字母用新原型编好的（py）；新原型里没有的（检查新存的）照英文名的每个词取头一个字母。作者页的列表、时间轴在 fakePages.ts。
import { AUTHORS_PATH, PIN_PATH, PROFILE_PATH } from '../authorProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

/** 新原型里一个作者（新原型/数据-收藏.js 的 authors，数据-生成.js 编的也一样） */
export interface PrototypeProfile {
  name: string;
  py?: string;
  bio?: string;
  pinned?: boolean;
}

const fail = (status: number, error: string): FakeReply => ({ status, body: { error } });

export function fakeAuthors(prototype: () => Readonly<Record<string, PrototypeProfile>>) {
  /** 置顶的（作者编号）；一开始照新原型 */
  let pins: Set<string> | null = null;
  const pinned = () => (pins ??= new Set(Object.entries(prototype()).flatMap(([id, one]) => (one.pinned ? [id] : []))));

  function authors(items: readonly WireItem[], source: string) {
    const latest = new Map<string, { item: WireItem; count: number }>();
    for (const item of items) {
      const id = item.author_id ?? '';
      if (item.source !== source || !id) continue;
      const was = latest.get(id);
      if (!was) latest.set(id, { item, count: 1 });
      else latest.set(id, { item: item.saved_at > was.item.saved_at ? item : was.item, count: was.count + 1 });
    }
    return [...latest].map(([id, { item, count }]) => {
      const name = item.author_name || item.author_handle;
      const py = prototype()[id]?.py ?? spell(name);
      const first = py[0]?.toUpperCase() ?? '';
      return { id, name, handle: item.author_handle, avatar: item.avatar ?? null, initials: py, letter: /^[A-Z]$/.test(first) ? first : '#', count, last_saved: item.saved_at, pinned: pinned().has(id) };
    });
  }

  /** 这条路假外框认不认；认就回话 */
  function answer(items: readonly WireItem[], method: string, path: string, params: URLSearchParams, body: string | undefined): FakeReply | null {
    if (path !== AUTHORS_PATH && path !== PROFILE_PATH && path !== PIN_PATH) return null;
    if (path === PIN_PATH) {
      if (method !== 'POST') return fail(405, `${path} 不收 ${method}`);
      let fields: Record<string, unknown>;
      try {
        fields = JSON.parse(body ?? '') as Record<string, unknown>;
      } catch {
        return fail(400, '正文不是合法的 JSON');
      }
      const { source, id, pinned: on } = fields;
      if (typeof source !== 'string' || typeof id !== 'string' || typeof on !== 'boolean') return fail(400, 'source、id、pinned 都要写');
      if (on) pinned().add(id);
      else pinned().delete(id);
      const one = authors(items, source).find((author) => author.id === id);
      return one ? { status: 200, body: one } : fail(404, '此作者没有已保存的内容，可能已被删除');
    }
    if (method !== 'GET') return fail(405, `${path} 不收 ${method}`);
    const source = params.get('source');
    if (!source) return fail(400, 'source 要来源的编号，例如 x');
    if (path === AUTHORS_PATH) return { status: 200, body: { authors: authors(items, source) } };
    const id = params.get('id') ?? '';
    const one = authors(items, source).find((author) => author.id === id);
    if (!one) return fail(404, '此作者没有已保存的内容，可能已被删除');
    const bio = prototype()[id]?.bio;
    return { status: 200, body: { author: one, ...(bio ? { bio } : {}), url: `https://x.com/${one.handle}` } };
  }

  return { answer, list: authors };
}

/** 新原型里没编拼音的：每个英文词的头一个字母（中文的照后台要查拼音，这里不做） */
function spell(name: string): string {
  return (name.toLowerCase().match(/[a-z0-9]+/g) ?? []).map((word) => word[0]).join('');
}

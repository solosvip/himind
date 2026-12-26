// 假外框照后台的样子回阅读状态和标星的两条路（app/Sources/Agent/Window/MarkRoutes.swift、Library/ItemMarks.swift，第 12 张工单）：
// 标几条（回真的变了的那几条，后台还会说它们变了）、各来源各几条（连同每个分类几条，第 13 张工单）。
// 条数只数不在废纸篓里的，废纸篓里几条另写（trashed，第 15 张工单）。
import type { Category } from '../categoryProtocol';
import { MARK_PATH, TALLIES_PATH } from '../markProtocol';
import type { WireItem } from '../protocol';
import { countedIn } from './fakeCategories';
import type { FakeReply } from './fakePages';

export interface MarkAnswer extends FakeReply {
  /** 标过以后的整张表、真的变了的那几条（只有标成了才有） */
  items?: WireItem[];
  changed?: number[];
}

/** 这条路假外框认不认；认就回话 */
export function answerMarks(items: readonly WireItem[], all: readonly Category[], method: string, path: string, body: string | undefined): MarkAnswer | null {
  if (path === TALLIES_PATH) {
    if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    return { status: 200, body: { sources: tallies(items), categories: categoryTallies(items, all) } };
  }
  if (path !== MARK_PATH) return null;
  if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
  let change: { ids?: unknown; read?: unknown; starred?: unknown; withheld?: unknown };
  try {
    change = JSON.parse(body ?? '');
  } catch {
    return { status: 400, body: { error: '要标的不是合法的 JSON' } };
  }
  const { ids, read, starred, withheld } = change;
  if (!Array.isArray(ids) || ids.length === 0 || !ids.every((id) => Number.isInteger(id) && id > 0)) return { status: 400, body: { error: 'ids 要 1～3000 个收藏的编号' } };
  if ([read, starred, withheld].every((one) => one === undefined)) return { status: 400, body: { error: 'read、starred、withheld 至少写一样' } };
  if (![read, starred, withheld].every((one) => one === undefined || typeof one === 'boolean')) return { status: 400, body: { error: '要写 true 或 false' } };
  const asked = [...new Set(ids as number[])];
  // 只留写了的那几样
  const wanted = Object.fromEntries(Object.entries({ read, starred, withheld }).filter(([, value]) => value !== undefined)) as Partial<WireItem>;
  const differs = (item: WireItem) =>
    (['read', 'starred', 'withheld'] as const).some((one) => wanted[one] !== undefined && (item[one] ?? false) !== wanted[one]);
  const changed = asked.filter((id) => items.some((item) => item.id === id && differs(item)));
  const next = items.map((item) => (changed.includes(item.id) ? { ...item, ...wanted } : item));
  return { status: 200, body: { changed }, items: next, changed };
}

function tallies(items: readonly WireItem[]) {
  const by = new Map<string, { source: string; total: number; unread: number; starred: number; trashed: number; unsorted: number; archived: number }>();
  for (const item of items) {
    const one = by.get(item.source) ?? { source: item.source, total: 0, unread: 0, starred: 0, trashed: 0, unsorted: 0, archived: 0 };
    by.set(item.source, one);
    if (item.trashed) {
      one[item.archived ? 'archived' : 'trashed'] += 1;
      continue;
    }
    one.total += 1;
    if (!item.read) one.unread += 1;
    if (item.starred) one.starred += 1;
    if (!(item.categories ?? []).length) one.unsorted += 1;
  }
  return [...by.values()].sort((a, b) => a.source.localeCompare(b.source));
}

/** 各来源每个分类几条（上一层的连子分类里的一起算）；一条都没有的不写，按分类编号、来源排 */
function categoryTallies(items: readonly WireItem[], all: readonly Category[]) {
  const by = new Map<string, { category: number; source: string; count: number }>();
  for (const item of items) {
    if (item.trashed) continue;
    for (const category of countedIn(item.categories, all)) {
      const key = `${category}\t${item.source}`;
      const one = by.get(key) ?? { category, source: item.source, count: 0 };
      one.count += 1;
      by.set(key, one);
    }
  }
  return [...by.values()].sort((a, b) => a.category - b.category || a.source.localeCompare(b.source));
}

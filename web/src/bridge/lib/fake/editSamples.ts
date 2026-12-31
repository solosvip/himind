// 编的几批改动（助手第 07 张）：归过一遍类的（归好的、新建的、放错的、拿不准的都有），标星的，放进一个分类的。
// 说的都是编的收藏现在真的那个样子：写着「放进了 AI 工具」的，它现在就在那一类里，撤一处看得见它出来。检查只摆了几条收藏时，凑不出来的那一批不列。
import { categorySet, type Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';

export interface WirePlace {
  id?: number;
  name: string;
  up?: string;
}

export interface WireRow {
  id: number;
  kind: 'filed' | 'starred' | 'read' | 'trashed' | 'reason' | 'made' | 'renamed' | 'noted' | 'moved' | 'merged' | 'removed' | 'worded' | 'marked';
  state: 'done' | 'undone' | 'unsure' | 'asked' | 'declined';
  item?: number;
  place?: WirePlace;
  from: WirePlace[];
  to: WirePlace[];
  options: WirePlace[];
  on?: boolean;
  text?: string;
  was?: string;
  /** 改的是知识库、提示词的（fakeKnowledgeEdits.ts） */
  known?: { topic?: string; name: string; claim?: string; said?: string; section?: string; passage?: string };
  prompt?: { id?: number; title: string };
  quote?: { item?: { key: string; kind: 'item'; title: string; id: number; source: string; author?: string }; text: string };
  mine?: boolean;
  why?: string;
  note?: string;
}

export interface WireBatch {
  id: number;
  kind: 'sort' | 'change' | 'check';
  title: string;
  /** 用户说的哪一句 */
  said?: string;
  state: 'running' | 'done' | 'stopped' | 'failed';
  problem?: string;
  began_at: string;
  total: number;
  seen: number;
  unsorted: number;
  counts: { category: number; count: number }[];
  /** 每日检查的：看了什么（fakeCheck.ts） */
  looked?: { items: number; prompts: number; claims: number; more: boolean };
  rows: WireRow[];
}

export function placeOf(one: Category, all: readonly Category[]): WirePlace {
  const up = all.find((had) => had.id === one.parent)?.name;
  return { id: one.id, name: one.name, ...(up && { up }) };
}

const DAY = 86_400_000;
const ago = (days: number) => new Date(Date.now() - days * DAY).toISOString();
const WHYS = ['讲的是怎么一步步做', '推荐了一样能用的东西', '说的是自己的做法', '给了能照抄的写法'];

export function editSamples(items: readonly WireItem[], categories: readonly Category[]): WireBatch[] {
  let next = 1;
  const shared = categories.filter((one) => !one.source), last = shared.at(-1);
  const kept = items.filter((one) => !one.trashed && categorySet(one.source) === null).slice(0, 400);
  const inside = (id: number) => kept.filter((one) => one.categories?.length === 1 && one.categories[0] === id);
  const row = (item: WireItem, more: Partial<WireRow>): WireRow =>
    ({ id: next++, kind: 'filed', state: 'done', item: item.id, from: [], to: [], options: [], why: WHYS[item.id % WHYS.length], ...more });
  const batch = (id: number, title: string, said: string, days: number, rows: WireRow[], more: Partial<WireBatch> = {}): WireBatch[] =>
    rows.length ? [{ id, kind: 'change', title, said, state: 'done', began_at: ago(days), total: 0, seen: 0, unsorted: 0, counts: [], ...more, rows }] : [];

  const [tools, wrote] = [shared.find((one) => one.name === 'AI 工具'), last && placeOf(last, shared)];
  const put = tools ? inside(tools.id).slice(0, 3) : [], stars = kept.filter((one) => one.starred).slice(0, 5);
  const placed = batch(1, `放进「${tools?.name}」`, '这几个小工具放到一起', 3, put.map((item) => row(item, { to: [placeOf(tools!, shared)], why: undefined })));
  const starred = batch(2, '标星', '讲标题怎么起的那几条都标星', 2, stars.map((item) => row(item, { kind: 'starred', on: true, why: undefined })));
  if (!last || !wrote || kept.length < 12) return [...starred, ...placed];

  // 归过一遍类的：最后那个分类当作这回新建的，倒数第二个里的当作原来放错了
  const second = shared.at(-2)!, rest = shared.slice(0, -2);
  const fit = rest.flatMap((shelf) => inside(shelf.id).filter((one) => !put.includes(one)).map((item) => row(item, { to: [placeOf(shelf, shared)] })));
  const wrong = inside(second.id).filter((one) => !put.includes(one)).slice(0, 5)
    .map((item, at) => {
      const from = placeOf(rest[at % rest.length] ?? last, shared);
      return row(item, { from: [from], to: [placeOf(second, shared)], ...(at % 3 === 1 && { mine: true }) });
    });
  const fresh = [
    row(kept[0]!, { kind: 'made', item: undefined, place: wrote, why: '标题怎么起、开头怎么写' }),
    ...kept.filter((one) => one.categories?.includes(last.id)).map((item) => row(item, { to: [wrote] })),
  ];
  const unsure = kept.filter((one) => !one.categories?.length).slice(0, 7)
    .map((item, at) => {
      const options = shared.slice(at % 3, (at % 3) + (at % 4 === 3 ? 0 : 2)).map((one) => placeOf(one, shared));
      return row(item, { state: 'unsure', options, why: '几类都沾一点' });
    });
  const rows = [...fit, ...wrong, ...fresh, ...unsure], unsorted = fit.length + fresh.length - 1 + unsure.length;
  const before = (id: number) =>
    kept.filter((one) => one.categories?.includes(id)).length +
    rows.reduce((sum, one) => sum - Number(one.to.some((to) => to.id === id)) + Number(one.from.some((from) => from.id === id)), 0);
  const counts = shared.map((one) => ({ category: one.id, count: before(one.id) })).filter((one) => one.count > 0), total = unsorted + wrong.length + 12;
  return [...batch(3, '整理尚未归类的和放错的', '把没分类的归一下，放错的也挪一挪', 1, rows, { kind: 'sort', total, seen: total, unsorted, counts }), ...starred, ...placed];
}

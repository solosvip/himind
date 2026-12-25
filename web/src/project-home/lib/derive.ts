// 照现在的条件，算出 GitHub 首页那面墙上该有什么、分成哪几堆，分类条、时间轴上各写几（GitHub这条线第 11 张，照搬 HiGitHub 的 results）。只算不画。
import type { Category, HomeFacts, Item } from '../../bridge';
import type { Filter } from '../../bridge';
import { parseAddress, sameProject, type Address } from './link';
import type { Finder, Hit } from './match';
import { monthKey, parseTimeCue, type TimeCue } from './timeCue';
import { tierFor, type Tier } from './wallLayout';

/** 找意思相近的走到哪了：没在找、正在找、找回来了（最像的在前） */
export interface Similar {
  text: string;
  phase: 'off' | 'asking' | 'done';
  ids: readonly number[];
}

export interface HomeQuery {
  text: string;
  /** 在时间轴上拖出来的 */
  range: TimeCue | null;
  /** 「部分匹配」那一堆展开着 */
  weakOpen: boolean;
}

export type GroupKey = 'fresh' | 'main' | 'weak' | 'similar';

export interface HomeGroup {
  key: GroupKey;
  items: readonly Item[];
  tier: Tier;
  heading?: string;
  /** 标题后面淡一档的那半句 */
  note?: string;
  /** 标题最右边的一颗按钮 */
  action?: string;
  /** 能收起来的；收着没有 */
  folds?: boolean;
  collapsed?: boolean;
  months?: boolean;
}

export interface HomeInput {
  /** 收着的全部项目，新的在前 */
  items: readonly Item[];
  facts: ReadonlyMap<number, HomeFacts>;
  categories: readonly Category[];
  find: Finder;
  query: HomeQuery;
  similar: Similar;
  /** 在哪个分类（连它的子分类）；none 是尚未归类 */
  category?: number | 'none';
  filter?: Filter;
  /** 已经在这张「未读」「星标」里的：读过了、去掉星标了也先留着 */
  kept?: ReadonlySet<number>;
  today: Date;
}

export interface HomeView {
  groups: HomeGroup[];
  /** 摆着的，照眼睛看到的先后 */
  items: Item[];
  hits: ReadonlyMap<number, Hit> | null;
  time: TimeCue | null;
  /** 拿掉时间以后要找的话 */
  rest: string;
  /** 贴的是网址：哪个项目，或者不是项目 */
  address: Address | null;
  /** 给了条件：字、时间、分类有一样就算 */
  narrowed: boolean;
  /** 主要那一堆几个，和一共几个 */
  count: number;
  total: number;
  /** 每个分类在这些条件下有几个（上一层连子分类里的一起算），none 是尚未归类；没有的是 0 */
  counts: ReadonlyMap<number | 'none', number>;
  /** 不分类一共几个 */
  countAll: number;
  /** 收过东西的分类 */
  used: ReadonlySet<number | 'none'>;
  /** 每个月几个；lit 是对得上的，没给条件是 null */
  months: ReadonlyMap<number, number>;
  lit: ReadonlyMap<number, number> | null;
  /** 对得上的主要那一堆，没照分类筛（停在一个分类上时时间轴照它亮） */
  primary: readonly Item[];
}

/** 意思相近的最多补几个：再往后的已经不太像了 */
const MOST_SIMILAR = 8;

/** 一个项目算在哪几个分类里：放着的和它们的上一层；哪都没放是 none */
export function homesOf(item: Item, categories: ReadonlyMap<number, Category>): (number | 'none')[] {
  if (item.categories.length === 0) return ['none'];
  return [...new Set(item.categories.flatMap((id) => [id, categories.get(id)?.parent ?? id]))];
}

export function deriveHome(input: HomeInput): HomeView {
  const { facts, find, query, similar, category, filter, kept, today } = input;
  const byId = new Map(input.categories.map((one) => [one.id, one]));
  const passes = (item: Item) => !filter || kept?.has(item.id) || (filter === 'unread' ? !item.read : item.starred);
  const items = input.items.filter(passes);
  // 网址照网址认，不当词搜，也不管分类和时间
  const address = parseAddress(query.text), link = address?.project;
  const { cue, rest } = address ? { cue: null, rest: '' } : parseTimeCue(query.text, today);
  const time = address ? null : (query.range ?? cue);
  const hits = address ? new Map(items.filter((item) => link && sameProject(item, link)).map((item) => [item.id, EXACT])) : find(rest);

  const strong = hits ? items.filter((item) => hits.get(item.id)?.strong) : items;
  const weak = hits ? items.filter((item) => hits.get(item.id)?.strong === false) : [];
  // 一个完全对上的都没有，沾边的当主角
  const fallback = strong.length === 0 && weak.length > 0;
  const primary = fallback ? weak : strong;

  const homes = new Map(items.map((item) => [item.id, homesOf(item, byId)]));
  const inTime = ({ savedAt }: Item) => !time || (savedAt >= time.from && savedAt <= time.to);
  const inside = (item: Item) => address !== null || category === undefined || homes.get(item.id)!.includes(category);
  const fits = (item: Item) => inTime(item) && inside(item);

  const timely = primary.filter(inTime);
  const tally = <K>(list: readonly Item[], keys: (item: Item) => readonly K[]) => {
    const found = new Map<K, number>();
    for (const item of list) for (const key of keys(item)) found.set(key, (found.get(key) ?? 0) + 1);
    return found;
  };
  const monthly = (list: readonly Item[]) => tally(list, (item) => [monthKey(item.savedAt)]);

  const score = (item: Item) => hits?.get(item.id)?.score ?? 0;
  const ranked = (list: readonly Item[]) => (hits ? [...list].sort((a, b) => score(b) - score(a)) : [...list]);
  const main = ranked(primary.filter(fits));
  const extra = fallback ? [] : ranked(weak.filter(fits));
  const narrowed = hits !== null || time !== null || category !== undefined;

  const groups: HomeGroup[] = [];
  // 什么条件都没给时，刚收进来的单独摆在最上面；一找东西就和大家混在一起
  const fresh = narrowed || filter ? [] : main.filter((item) => facts.get(item.id)?.fresh);
  const old = fresh.length ? main.filter((item) => !facts.get(item.id)?.fresh) : main;
  if (fresh.length) groups.push({ key: 'fresh', items: fresh, tier: 'm', heading: `新收藏的 ${fresh.length} 个项目`, note: freshNote(fresh, facts), action: '归入全部' });
  if (old.length) {
    const heading = fallback ? `没有完全匹配的项目，以下 ${old.length} 个部分匹配` : undefined;
    groups.push({ key: 'main', items: old, tier: tierFor(old.length), months: !hits, heading });
  }
  if (extra.length) {
    const alone = old.length === 0;
    const heading = alone ? `没有完全匹配的项目，以下 ${extra.length} 个部分匹配` : `部分匹配的 ${extra.length} 个`;
    groups.push({ key: 'weak', items: extra, tier: alone ? tierFor(extra.length) : 's', heading, folds: !alone, collapsed: !alone && !query.weakOpen });
  }
  if (hits && !address) {
    const near = nearGroup(similar, new Map(items.filter(fits).map((item) => [item.id, item])), groups);
    if (near) groups.push(near);
  }

  return {
    groups,
    items: groups.flatMap((group) => (group.collapsed ? [] : group.items)),
    hits,
    time,
    rest,
    address,
    narrowed,
    count: main.length,
    total: items.length,
    counts: tally(timely, (item) => homes.get(item.id)!),
    countAll: timely.length,
    used: new Set([...homes.values()].flat()),
    months: monthly(items),
    lit: hits || category !== undefined ? monthly(primary.filter(inside)) : null,
    primary,
  };
}

const EXACT: Hit = { strong: true, score: 1, pieces: [], where: null };

/** 意思相近的，总摆在最后：补上的时候，已经摆出来的都不挪地方。收着没展开的「部分匹配」里有的，提到这里来 */
function nearGroup({ phase, ids }: Similar, fitting: ReadonlyMap<number, Item>, groups: readonly HomeGroup[]): HomeGroup | null {
  if (phase === 'off') return null;
  const shown = new Set(groups.flatMap((group) => (group.collapsed ? [] : group.items.map((item) => item.id))));
  const items = ids.flatMap((id) => (shown.has(id) ? [] : (fitting.get(id) ?? []))).slice(0, MOST_SIMILAR);
  const alone = groups.length === 0;
  if (items.length) {
    const heading = alone ? `没有匹配的项目，以下 ${items.length} 个意思相近` : `意思相近的 ${items.length} 个`;
    return { key: 'similar', items, tier: alone ? tierFor(items.length) : 's', heading };
  }
  return phase === 'asking' ? { key: 'similar', items: [], tier: 's', heading: '正在查找意思相近的项目' } : null;
}

/** 刚收进来的那几个，介绍写到哪了 */
function freshNote(items: readonly Item[], facts: ReadonlyMap<number, HomeFacts>): string | undefined {
  const phases = items.map((item) => facts.get(item.id)?.state?.phase);
  const count = (phase: string) => phases.filter((one) => one === phase).length;
  if (count('waiting')) return `${count('waiting')} 个正在生成介绍`;
  return count('failed') ? `${count('failed')} 个未能生成介绍` : undefined;
}

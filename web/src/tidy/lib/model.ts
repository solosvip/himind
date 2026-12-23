// 整理备份的规则（备份整理第 04 张，docs/adr/0014）：四类差异、筛选、全选、每一条怎么办、开始前的清单。只算，不碰界面。
// 后台记着的决定（item.choice）是底子；这一回改了的记在 edits 里（null 是改回没决定），点「开始整理」时只把改了的发给后台。
// 成批勾的（全选、按着 ⇧ 连着选，'all'）和一条条点的（'one'）分开记：成批勾以后点「从备份删除」，原网站也没有了的那几条不跟着删，要自己点上才删；
// 本机异常里备份中也没有的，点「从备份恢复」时跳过（取不回来）。
import { TIDY_KINDS, type TidyChoice, type TidyItem, type TidyKind } from '../../bridge';

export type Kind = TidyKind;
export type Choice = TidyChoice;

/** 这一条少的（多的）是什么：图片、视频、文件、整条收藏（彻底删除的） */
export type Part = 'image' | 'video' | 'file' | 'whole';

/** 一条差异：后台给的一行，加一个认它的 key（同一个文件夹可能同时在仅在备份和本机异常里） */
export interface Difference extends TidyItem {
  key: string;
}

export const toDifference = (item: TidyItem): Difference => ({ ...item, key: `${item.kind}:${item.folder}` });

/** 分类的先后：照后台的写法，要决定的两类在前 */
export const KINDS: readonly Kind[] = TIDY_KINDS;

/** 这一类要不要用户决定；不要的只给看 */
export const decidable = (kind: Kind) => kind === 'only' || kind === 'broken';

/** 这一类能选哪几样 */
export const choicesOf = (kind: Kind): readonly Choice[] => (kind === 'only' ? ['restore', 'keep', 'delete'] : kind === 'broken' ? ['restore'] : []);

/** 备份里也没有：取不回来（本机异常才会这样，后台给的 places 是空的） */
export const missing = (one: Difference) => one.kind === 'broken' && one.places.length === 0;

export const partsOf = (one: Difference): Part[] => [
  ...(one.whole ? (['whole'] as const) : []),
  ...(one.images ? (['image'] as const) : []),
  ...(one.videos ? (['video'] as const) : []),
  ...(one.files ? (['file'] as const) : []),
];

export interface Filter {
  source: string | null;
  part: Part | null;
}

export const matches = (one: Difference, filter: Filter) =>
  (filter.source === null || one.source === filter.source) && (filter.part === null || partsOf(one).includes(filter.part));

/** 勾着哪几条、怎么勾上的：成批勾的（全选、⇧ 连着选）是 'all'，一条条点的是 'one' */
export type Picked = ReadonlyMap<string, 'all' | 'one'>;

/** 全选那个勾：全勾着、勾着一部分、一条没勾 */
export function allState(shown: readonly Difference[], picked: Picked): boolean | 'mixed' {
  const count = shown.filter((one) => picked.has(one.key)).length;
  return count === 0 ? false : count === shown.length ? true : 'mixed';
}

/** 点全选：没全勾上就把筛出来的全勾上（已经勾着的照旧），全勾上了就全去掉；没筛出来的不动 */
export function toggleAll(shown: readonly Difference[], picked: Picked): Picked {
  const next = new Map(picked);
  const on = allState(shown, picked) !== true;
  for (const one of shown) {
    if (!on) next.delete(one.key);
    else if (!next.has(one.key)) next.set(one.key, 'all');
  }
  return next;
}

/** 点一条：勾上、去掉 */
export function toggleOne(key: string, picked: Picked): Picked {
  const next = new Map(picked);
  if (!next.delete(key)) next.set(key, 'one');
  return next;
}

/** 按着 ⇧ 点（⇧↑↓）：从上一回点的那条到这条，全勾上。和全选一样算成批勾的（一条条点过的照旧） */
export function pickRange(shown: readonly Difference[], from: string | null, to: string, picked: Picked): Picked {
  const a = shown.findIndex((one) => one.key === from);
  const b = shown.findIndex((one) => one.key === to);
  if (a < 0 || b < 0) return toggleOne(to, picked);
  const next = new Map(picked);
  for (const one of shown.slice(Math.min(a, b), Math.max(a, b) + 1)) if (!next.has(one.key)) next.set(one.key, 'all');
  return next;
}

/** 这一回改了的：key → 定成什么（null 是改回没决定） */
export type Edits = ReadonlyMap<string, Choice | null>;

/** 这一条现在定的是什么：这一回改过的照改的，没改过的照后台记着的 */
export const choiceOf = (one: Difference, edits: Edits): Choice | null => (edits.has(one.key) ? edits.get(one.key)! : one.choice);

/** 后台上回恢复没成、这一回还没动过的：右边写「未能恢复」，不写「从备份恢复」（写着要恢复、其实不会再试）；再选一回恢复是重试，点 × 是不恢复了 */
export const failedOf = (one: Difference, edits: Edits): boolean => !edits.has(one.key) && one.choice === 'restore' && one.problem !== null;

/** 这一条要不要发给后台：和后台记着的不一样；上回没做成的又选了一回同样的（重试） */
export function changed(one: Difference, edits: Edits): boolean {
  if (!edits.has(one.key)) return false;
  const next = edits.get(one.key)!;
  return next !== one.choice || (next !== null && one.problem !== null);
}

/** 跳过的：全选带上的原网站已没有的（从备份删除时），备份中也没有的（恢复时） */
export interface Skipped {
  lost: number;
  missing: number;
}

/** 给勾着的定下怎么办。跳过的还勾着，等用户自己定 */
export function decide(all: readonly Difference[], picked: Picked, choice: Choice, edits: Edits): { edits: Edits; picked: Picked; skipped: Skipped } {
  const next = new Map(edits);
  const left = new Map<string, 'all' | 'one'>();
  const skipped: Skipped = { lost: 0, missing: 0 };
  for (const one of all) {
    const how = picked.get(one.key);
    if (!how) continue;
    if (!choicesOf(one.kind).includes(choice)) left.set(one.key, how);
    else if (choice === 'delete' && one.lost && how === 'all') {
      left.set(one.key, how);
      skipped.lost += 1;
    } else if (choice === 'restore' && missing(one)) {
      left.set(one.key, how);
      skipped.missing += 1;
    } else next.set(one.key, choice);
  }
  return { edits: next, picked: skipped.lost || skipped.missing ? left : new Map(), skipped };
}

/** 去掉这一条定的（右边标签上的 ×） */
export function undecide(one: Difference, edits: Edits): Edits {
  const next = new Map(edits);
  next.set(one.key, null);
  return next;
}

/** 一上来改的：本机异常还没定、备份里有的，默认从备份恢复；别的不替用户定 */
export const startEdits = (all: readonly Difference[]): Edits =>
  new Map(all.filter((one) => one.kind === 'broken' && one.choice === null && !missing(one)).map((one) => [one.key, 'restore' as const]));

export interface Sum {
  count: number;
  bytes: number;
}

const add = (sum: Sum, one: Difference): Sum => ({ count: sum.count + 1, bytes: sum.bytes + (one.bytes ?? 0) });
const ZERO: Sum = { count: 0, bytes: 0 };

/** 这一回改了的：定成恢复、只留在备份、从备份删除的各几条多大；改回没决定的几条；要删的里面原网站也没有了的几条 */
export interface Plan {
  restore: Sum;
  keep: Sum;
  delete: Sum;
  cancel: number;
  deleteLost: number;
}

export function planOf(all: readonly Difference[], edits: Edits): Plan {
  const plan: Plan = { restore: ZERO, keep: ZERO, delete: ZERO, cancel: 0, deleteLost: 0 };
  for (const one of all) {
    if (!changed(one, edits)) continue;
    const choice = edits.get(one.key)!;
    if (choice === null) plan.cancel += 1;
    else plan[choice] = add(plan[choice], one);
    if (choice === 'delete' && one.lost) plan.deleteLost += 1;
  }
  return plan;
}

export const isEmpty = (plan: Plan) => !plan.restore.count && !plan.keep.count && !plan.delete.count && !plan.cancel;

/** 这一回要发给后台的 */
export const decisionsOf = (all: readonly Difference[], edits: Edits) =>
  all.filter((one) => changed(one, edits)).map((one) => ({ kind: one.kind, folder: one.folder, choice: edits.get(one.key)! }));

/** 这一回改了的里面，后台现在算没恢复成的几条：记决定以后都不算了（重试的变回排着，改了主意的不再是恢复） */
export const leavingFailed = (all: readonly Difference[], edits: Edits) =>
  all.filter((one) => changed(one, edits) && one.choice === 'restore' && one.problem !== null).length;

/** 做完重新列出来以后，这一回要恢复的有几条没成（还在、带着原因） */
export const failedAfter = (all: readonly Difference[], edits: Edits, after: ReadonlyMap<string, Difference>) =>
  all.filter((one) => changed(one, edits) && edits.get(one.key) === 'restore' && after.get(one.key)?.problem).length;

/** 勾着的几条、多大 */
export const sumOf = (all: readonly Difference[], picked: Picked): Sum => all.reduce((sum, one) => (picked.has(one.key) ? add(sum, one) : sum), ZERO);

export const countOf = (all: readonly Difference[], kind: Kind) => all.reduce((sum, one) => sum + (one.kind === kind ? 1 : 0), 0);

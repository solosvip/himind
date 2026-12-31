// 把助手改过的一批摊成画得出来的样子（纯函数）：归过类的分四格——归好的、新建的、放错的、拿不准的，右边每类原来几条、现在几条；
// 点名改的一条收藏一行，改分类自己的另列。认同一类照编号，改过名的还是它；撤掉的新分类没有编号了，照「名字＋上一层」。
import type { EditBatch, EditPlace, EditRow } from '../../bridge';
import { knownText, promptText } from './spotText';

/** 归好的、新建的、放错的、拿不准的 */
const TABS = ['fit', 'made', 'wrong', 'ask'] as const;
export type Tab = (typeof TABS)[number];

/** 一类，和放进去的几条 */
export interface Shelf {
  key: string;
  place: EditPlace;
  /** 这一批新建的：建它的那一处 */
  made: EditRow | null;
  rows: EditRow[];
}

export interface Sorted {
  fit: Shelf[];
  made: Shelf[];
  /** 放错的：AI 放的，用户自己放的 */
  wrong: { ai: EditRow[]; mine: EditRow[] };
  ask: EditRow[];
}

export const keyOf = ({ name, up }: Pick<EditPlace, 'name' | 'up'>) => `${up ?? ''}\n${name}`;
/** 这一批里提到的分类，各认作哪一类 */
function namer(rows: readonly EditRow[]): (place: EditPlace) => string {
  const keys = new Map<number, string>(), made = rows.filter((one) => one.kind === 'made');
  for (const { place, from, to } of [...made, ...rows]) {
    for (const one of [place, ...from, ...to]) if (one && one.id !== null && !keys.has(one.id)) keys.set(one.id, keyOf(one));
  }
  return (place) => (place.id === null ? undefined : keys.get(place.id)) ?? keyOf(place);
}
const doneIn = (rows: readonly EditRow[]) => rows.filter((one) => one.state === 'done').length;

/** order 是一类排在第几；不写照先来后到（正看着它归的：往后长，不插到前面去） */
export function sortedOf({ rows }: Pick<EditBatch, 'rows'>, order?: (place: EditPlace) => number): Sorted {
  const keyIn = namer(rows), shelves = new Map<string, Shelf>(), wrong: Sorted['wrong'] = { ai: [], mine: [] }, ask: EditRow[] = [];
  for (const row of rows) if (row.kind === 'made' && row.place) shelves.set(keyIn(row.place), { key: keyIn(row.place), place: row.place, made: row, rows: [] });
  for (const row of rows) {
    const [to] = row.to;
    if (row.kind !== 'filed') continue;
    if (row.state === 'unsure' || row.options.length) ask.push(row);
    else if (row.from.length) wrong[row.mine ? 'mine' : 'ai'].push(row);
    else if (to) {
      const key = keyIn(to), shelf = shelves.get(key) ?? { key, place: to, made: null, rows: [] };
      shelf.rows.push(row);
      shelves.set(key, shelf);
    }
  }
  const all = [...shelves.values()].filter((one) => one.rows.length);
  const fit = all.filter((one) => !one.made);
  return { fit: order ? fit.toSorted((a, b) => order(a.place) - order(b.place)) : fit, made: all.filter((one) => one.made), wrong, ask };
}

/** 四格里各是哪几处 */
const rowsIn = ({ fit, made, wrong, ask }: Sorted): Record<Tab, readonly EditRow[]> => ({
  fit: fit.flatMap((one) => one.rows),
  made: made.flatMap((one) => one.rows),
  wrong: [...wrong.ai, ...wrong.mine],
  ask,
});

/** 四格各几条 */
export function countsOf(sorted: Sorted): Record<Tab, number> {
  const { fit, made, wrong, ask } = rowsIn(sorted);
  return { fit: fit.length, made: made.length, wrong: wrong.length, ask: ask.length };
}

/** 有哪几格能看：没查放错的不列「放错的」，只查了放错的就那一格；想不到的来了也列着 */
export function tabsOf({ unsorted, total }: Pick<EditBatch, 'unsorted' | 'total'>, counts: Record<Tab, number>): Tab[] {
  return TABS.filter((tab) => counts[tab] > 0 || (tab === 'wrong' ? total > unsorted : unsorted > 0));
}

/** 归好的一组先列这么多条 */
export const FEW = 3;

/** 这一格现在摆着哪几条，照先后 */
export function shownIn(sorted: Sorted, tab: Tab, open: ReadonlySet<string>): number[] {
  const rows = tab === 'fit' ? sorted.fit.flatMap((one) => (open.has(one.key) ? one.rows : one.rows.slice(0, FEW))) : rowsIn(sorted)[tab];
  return rows.map((one) => one.item!);
}

/** 这一处在哪一格；归好的一组里先列的几条看不到它的，shut 是那一组 */
export function spotOf(sorted: Sorted, row: number, open: ReadonlySet<string>): { tab: Tab; shut: string | null } | null {
  const all = rowsIn(sorted), here = ({ id }: EditRow) => id === row, tab = TABS.find((one) => all[one].some(here));
  if (!tab) return sorted.made.some((one) => one.made?.id === row) ? { tab: 'made', shut: null } : null;
  const shelf = tab === 'fit' ? sorted.fit.find((one) => one.rows.some(here))! : null;
  return { tab, shut: shelf && !open.has(shelf.key) && shelf.rows.findIndex(here) >= FEW ? shelf.key : null };
}

/** 一组里现在放着几条（撤了的不算） */
export const onIn = ({ rows }: Shelf) => doneIn(rows);

/** 改了几处、撤了几处：整批撤、整批再改照它出 */
export const turnsOf = ({ rows }: Pick<EditBatch, 'rows'>) => ({ done: doneIn(rows), undone: rows.filter((one) => one.state === 'undone').length });

/** 「改了 20 处，撤销了 1 处」；一处都没有是空的 */
export const turnedText = ({ done, undone }: { done: number; undone: number }) =>
  [done > 0 && `改了 ${done} 处`, undone > 0 && `撤销了 ${undone} 处`].filter(Boolean).join('，');

export interface Bar {
  key: string;
  place: EditPlace;
  /** 这一批新建的；gone：连它也撤了 */
  made: boolean;
  gone: boolean;
  /** 开始的时候几条、现在几条 */
  was: number;
  now: number;
}

export interface Chart {
  /** 尚未归类：原来几条、还剩几条；这一批没有没分类的是 null */
  unsorted: { was: number; now: number } | null;
  bars: Bar[];
  /** 最长的那一类几条：各条照它画长短 */
  most: number;
}

/** 每类原来几条、现在几条。排在哪、最长的是多少，照一处都没撤时算：撤一处只有它自己变短，别的不跟着动 */
export function chartOf({ rows, counts, unsorted }: Pick<EditBatch, 'rows' | 'counts' | 'unsorted'>, order: (place: EditPlace) => number, live = false): Chart {
  const bars = new Map<string, Bar & { full: number }>(), keyIn = namer(rows);
  const at = (place: EditPlace) => {
    const key = keyIn(place), was = (place.id !== null && counts.get(place.id)) || 0;
    const bar = bars.get(key) ?? { key, place, made: false, gone: false, was, now: was, full: was };
    bars.set(key, bar);
    return bar;
  };
  let left = unsorted;
  for (const row of rows) {
    if (row.kind === 'made' && row.place) Object.assign(at(row.place), { made: true, gone: row.state === 'undone' });
    if (row.kind !== 'filed') continue;
    const done = Number(row.state === 'done'), planned = Number(row.options.length === 0 && row.state !== 'unsure');
    for (const [places, way] of [[row.to, 1], [row.from, -1]] as const) {
      for (const place of places) {
        const bar = at(place);
        bar.now += way * done;
        bar.full += way * planned;
      }
    }
    if (!row.from.length && row.to.length) left -= done;
  }
  const all = [...bars.values()], gain = (one: (typeof all)[number]) => one.full - one.was;
  const spot = (a: Bar, b: Bar) => order(a.place) - order(b.place);
  all.sort((a, b) => (live ? spot(a, b) : Number(b.made) - Number(a.made) || gain(b) - gain(a) || b.full - a.full || spot(a, b)));
  return {
    unsorted: unsorted ? { was: unsorted, now: left } : null,
    bars: all.filter((one) => one.full !== one.was || one.now !== one.was || one.made),
    most: Math.max(1, ...all.map((one) => Math.max(one.was, one.full, one.now))),
  };
}

/** 点名改的：改分类自己的几处；改收藏的一条一行，同一条改了几样的摆在一起 */
export function changesOf({ rows }: Pick<EditBatch, 'rows'>): { own: EditRow[]; items: ReadonlyMap<number, EditRow[]> } {
  const items = new Map<number, EditRow[]>();
  for (const row of rows) if (row.item !== null) items.set(row.item, [...(items.get(row.item) ?? []), row]);
  return { own: rows.filter((one) => one.item === null), items };
}

/** 改的全是知识库里同一页、题目上写着是哪一页的：一行行不再重复它 */
export function isTitled({ title, rows }: Pick<EditBatch, 'title' | 'rows'>): boolean {
  const name = rows[0]?.known?.name;
  return name !== undefined && title.includes(`「${name}」`) && rows.every((one) => one.known?.name === name);
}

/** 一格最上面那句。数跟着眼下的样子走：撤了几条、拿不准的放好了几条，都写在里面 */
export function leadText(batch: Pick<EditBatch, 'state' | 'seen' | 'total' | 'problem' | 'unsorted'>, tab: Tab, sorted: Sorted): string {
  const { seen, total } = batch;
  if (batch.state === 'running') return `看了 ${seen} / ${total} 条`;
  const rows = rowsIn(sorted)[tab], done = doneIn(rows), back = rows.length - done;
  if (tab === 'ask') {
    if (!rows.length) return '没有拿不准的。';
    if (!back) return `拿不准的 ${done} 条都放好了。`;
    return `${done ? `还有 ${back}` : `这 ${back}`} 条拿不准，没有动。点一下放进哪一类。`;
  }
  const head = batch.state === 'done' ? `${total} 条都看过了` : `看了 ${seen} / ${total} 条，${batch.state === 'stopped' ? '已停止' : `没有看完：${batch.problem ?? '模型没有回应'}`}`;
  const lead = tab === 'fit' ? `${head}${batch.state === 'done' ? '，' : '。'}` : tab === 'wrong' ? '已经分好的里面，' : '';
  if (!rows.length) return { fit: `${head}${batch.unsorted ? '，没有能放进现有分类的' : ''}。`, made: '没有新建分类。', wrong: `${lead}没有放错的。` }[tab];
  if (!done) return `${lead}${{ fit: '放进现有分类的', made: '放进新分类的', wrong: '改过的' }[tab]} ${back} 条都撤销了。`;
  const said = {
    fit: `这 ${done} 条放进了现有的分类`,
    made: `这 ${done} 条现有的分类都放不进，新建了${sorted.made.length > 1 ? ` ${sorted.made.length} 个分类` : '一个'}`,
    wrong: `这 ${done} 条放错了，已改好`,
  }[tab];
  return `${lead}${said}${back ? `；撤销了 ${back} 条` : ''}。`;
}

/** 一处改了什么，写成几个字；放进分类的另画（原来在哪、放进了哪） */
export function didText(row: EditRow, titled = false): string {
  const { kind, on, text, from, to } = row, name = row.place?.name ?? '';
  if (row.known) return knownText(row, row.known, titled);
  if (row.prompt) return promptText(row, row.prompt);
  if (kind === 'starred') return on ? '已标星' : '已取消标星';
  if (kind === 'read') return on ? '已标为已读' : '已标为未读';
  if (kind === 'trashed') return on ? '已移到废纸篓' : '已放回';
  if (kind === 'reason') return on ? `收藏原因「${text}」` : `去掉了收藏原因「${text}」`;
  if (kind === 'made') return `新建了分类「${name}」`;
  if (kind === 'renamed') return `「${name}」改名为「${text}」`;
  if (kind === 'noted') return text ? `「${name}」的说明改为「${text}」` : `去掉了「${name}」的说明`;
  if (kind === 'moved') return to[0] ? `「${name}」挪到了「${to[0].name}」下面` : `「${name}」从「${from[0]?.name ?? ''}」下面挪到了最上层`;
  if (kind === 'merged') return `「${name}」并进了「${to[0]?.name ?? ''}」`;
  return kind === 'removed' ? `删除了分类「${name}」` : '';
}

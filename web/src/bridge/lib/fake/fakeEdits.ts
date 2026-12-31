// 假外框里助手改过的（助手第 07 张，照后台 app/Sources/Agent/Assistant/Library+Edits.swift 的样子回）：记在内存里，刷新复原。
// 平常有编好的三批（editSamples.ts）；什么都没收过时一批都没有。撤、再改、点放哪，编的收藏和分类真的跟着变；用户后来又动过的不撤，写在 kept 里。
// 在聊天里说「归一下」就现场归一批（begin，一步看几条），说「标星」「放进」就点名改一批（change），都在 fakeAssistant.ts 里叫。
// 指着几处写的标注照字改（redo）：写了分类名字的换到那一类，写「拿出来」的拿出来，别的看不懂、不动。改知识库、提示词的（edit）在 fakeKnowledgeEdits.ts。
// 每日检查那张单子（fakeCheck.ts）也是这里的一批：不进名单，点「改」真的改过去，撤了又等着点。
// 检查经 window.__fakeShell.edits 摆布。
import type { Category } from '../categoryProtocol';
import { categorySet } from '../categoryProtocol';
import { EDIT_PATH, EDIT_PATHS, EDIT_PICK_PATH, EDIT_REDO_PATH, EDITS_PATH } from '../editProtocol';
import type { AssistantPlace } from '../assistantProtocol';
import type { WireItem } from '../protocol';
import { editSamples, placeOf, type WireBatch, type WirePlace, type WireRow } from './editSamples';
import { fakeCheck, type FakeCheckControls } from './fakeCheck';
import { fakeKnowledgeEdits, type KnowledgeEditsAround } from './fakeKnowledgeEdits';

export interface FakeEditsControls {
  /** 新的在前 */
  list: WireBatch[];
  /** 换成这样，说变了 */
  change(id: number, next: (was: WireBatch) => WireBatch): void;
  /** 每日检查 */
  check: FakeCheckControls;
}

export interface FakeEditsAround extends KnowledgeEditsAround {
  categories(): readonly Category[];
  /** 收藏、分类换成这样，说这几条变了 */
  put(next: { items?: WireItem[]; categories?: Category[] }, ids: number[]): void;
  moved(): void;
  /** 各功能选了哪个模型 */
  uses(): Record<string, string | undefined>;
  /** 每天自动检查开着没有 */
  daily(): boolean;
}

/** 现场归类：一步看几条 */
const TRIP = 6;
const without = <T>(all: readonly T[], gone: readonly T[]) => all.filter((one) => !gone.includes(one));

export function fakeEdits({ items, categories, put, moved, prompted, kb, uses, daily }: FakeEditsAround) {
  let list: WireBatch[] | null = null, nextRow = 10_000;
  const spots = fakeKnowledgeEdits({ items, prompted, kb });
  const empty = () => new URLSearchParams(globalThis.location?.search ?? '').has('empty');
  /** 网址带 ?edits=100 的，照编好的几批往前编够这么多，一天两批 */
  function older(all: WireBatch[]): WireBatch[] {
    const asked = Number(new URLSearchParams(globalThis.location?.search ?? '').get('edits') ?? 0);
    const more = Array.from({ length: Math.max(asked - all.length, 0) }, (_, at): WireBatch =>
      ({ ...all[1 + (at % 2)]!, id: 1000 + at, began_at: new Date(Date.now() - (4 + at / 2) * 86_400_000).toISOString() }));
    return [...all, ...more];
  }
  const controls: FakeEditsControls = {
    get list() {
      return (list ??= empty() ? [] : older(editSamples(items(), categories())));
    },
    set list(now) {
      list = now;
    },
    change(id, next) {
      controls.list = controls.list.map((one) => (one.id === id ? next(one) : one));
      moved();
    },
    get check() {
      return check.controls;
    },
  };
  const yes = (body: unknown) => ({ status: 200, body }), no = (status: number, error: string) => ({ status, body: { error } });
  const count = (batch: WireBatch, state: WireRow['state']) => batch.rows.filter((one) => one.state === state).length;
  const summary = (one: WireBatch) => {
    const [only] = one.rows, { topic, claim } = only?.known ?? {}, at = topic && one.rows.length === 1 && only!.state === 'done' && { topic, claim };
    return {
      id: one.id, kind: one.kind, title: one.title, said: one.said, state: one.state, began_at: one.began_at,
      done: count(one, 'done'), undone: count(one, 'undone'), unsure: count(one, 'unsure'), ...(at && only!.kind !== 'removed' && { at }),
    };
  };
  const set = (id: number, change: Partial<WireBatch>) => void (controls.list = controls.list.map((one) => (one.id === id ? { ...one, ...change } : one)));
  const idsOf = (places: readonly WirePlace[]) => places.flatMap((one) => one.id ?? []);

  /** 真的改过去、退回来；现在已经不是那个样子了回 false，什么都不动 */
  function apply(row: WireRow, forward: boolean): boolean {
    if (row.known || row.prompt) return spots.turn(row, forward);
    if (row.kind === 'made') {
      const id = row.place!.id!, had = categories().find((one) => one.id === id);
      if (forward === !!had || (had && items().some((one) => one.categories?.includes(id)))) return false;
      shelves.set(id, had ?? shelves.get(id)!);
      put({ categories: forward ? [...categories(), shelves.get(id)!] : without(categories(), [had!]) }, []);
      return true;
    }
    const item = items().find((one) => one.id === row.item);
    if (!item) return false;
    const change = (next: Partial<WireItem>) => put({ items: items().map((one) => (one === item ? { ...one, ...next } : one)) }, [item.id]);
    if (row.kind === 'starred' || row.kind === 'read') {
      if ((item[row.kind] ?? false) !== (forward ? !row.on : row.on)) return false;
      change({ [row.kind]: forward ? row.on : !row.on });
      return true;
    }
    if (row.kind !== 'filed') return true;
    const now = item.categories ?? [], [into, out] = forward ? [idsOf(row.to), idsOf(row.from)] : [idsOf(row.from), idsOf(row.to)];
    if (out.some((id) => !now.includes(id)) || into.some((id) => now.includes(id))) return false;
    change({ categories: [...without(now, out), ...into].sort((a, b) => a - b) });
    return true;
  }
  /** 撤掉的新分类长什么样 */
  const shelves = new Map<number, Category>();

  function turn(id: number, rows: number[] | undefined, forward: boolean) {
    const batch = controls.list.find((one) => one.id === id), kept: number[] = [];
    if (!batch) return no(404, '找不到这一批改动');
    if (batch.state === 'running' && batch.kind !== 'check') return no(409, '这一批还在整理，请先停止');
    // 每日检查列的：没点过的也能改，撤了又等着点
    const onSheet = id === check.controls.sheet, from = !forward ? 'done' : onSheet ? 'asked' : 'undone', back_to = onSheet ? 'asked' : 'undone';
    const wanted = batch.rows.filter((one) => one.state === from && (!rows || rows.includes(one.id)));
    const next = new Map(batch.rows.map((one) => [one.id, one]));
    // 要放进去的那一类跟着撤掉了的，先放回来
    const asked = (one: WireRow) => wanted.some((had) => idsOf(had.to).includes(one.place!.id!));
    const back = forward ? batch.rows.filter((one) => one.kind === 'made' && one.state === 'undone' && asked(one)) : [];
    const order = forward ? [...new Set([...back, ...wanted])] : wanted.toReversed();
    const done = (row: WireRow) =>
      next.set(row.id, row.options.length && !forward ? { ...row, state: 'unsure', to: [] } : { ...row, state: forward ? 'done' : back_to });
    for (const row of order) {
      if (apply(row, forward)) done(row);
      else kept.push(row.id);
    }
    // 新建的那一类空了，跟着没
    if (!forward) for (const row of next.values()) if (row.kind === 'made' && row.state === 'done' && apply(row, false)) done(row);
    set(id, { rows: [...next.values()] });
    moved();
    return yes({ batch: controls.list.find((one) => one.id === id), kept: kept.filter((one) => next.get(one)!.state === from) });
  }

  function pick(id: number, category: number | undefined) {
    const batch = controls.list.find((one) => one.rows.some((row) => row.id === id)), row = batch?.rows.find((one) => one.id === id);
    if (!batch || !row) return no(404, '找不到这一处');
    if (row.state === 'done' && !apply(row, false)) return yes({ batch, kept: [id] });
    let next: WireRow = { ...row, state: 'unsure', to: [] };
    const shelf = categories().find((one) => one.id === category);
    if (shelf) {
      const place = placeOf(shelf, categories()), options = row.options.some((one) => one.id === shelf.id) ? row.options : [...row.options, place];
      next = { ...row, state: 'done', to: [place], options };
      if (!apply(next, true)) return yes({ batch, kept: [id] });
    }
    set(batch.id, { rows: batch.rows.map((one) => (one === row ? next : one)) });
    moved();
    return yes({ batch: controls.list.find((one) => one.id === batch.id), kept: [] });
  }

  async function answer(method: string, path: string, raw: string | undefined, params = new URLSearchParams()) {
    if (check.paths.includes(path)) return check.answer(method, path, raw);
    // 眼下这张检查单不列；以前的几张，改过的才列
    const listed = (one: WireBatch) => one.kind !== 'check' || (one.id !== check.controls.sheet && count(one, 'done') > 0);
    if (path === EDITS_PATH) {
      const all = controls.list.filter(listed);
      return yes({ batches: all.slice(0, Number(params.get('limit') ?? 50)).map(summary), total: all.length });
    }
    if (path === EDIT_PATH) return yesOr(controls.list.find((one) => one.id === Number(params.get('id'))));
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    const { batch, rows, row, category } = JSON.parse(raw ?? '{}') as { batch: number; rows?: number[]; row: number; category?: number };
    if (path === EDIT_PICK_PATH) return pick(row, category);
    return turn(batch, rows, path === EDIT_REDO_PATH);
  }
  const yesOr = (batch: WireBatch | undefined) => (batch ? yes(batch) : no(404, '找不到这一批改动'));

  const add = (batch: Omit<WireBatch, 'id' | 'began_at'>, at = new Date().toISOString()) => {
    const id = Math.max(0, ...controls.list.map((one) => one.id)) + 1;
    controls.list = [{ ...batch, id, began_at: at }, ...controls.list];
    return id;
  };
  const filed = (item: WireItem, to: WirePlace[], from: WirePlace[] = [], more: Partial<WireRow> = {}): WireRow =>
    ({ id: nextRow++, kind: 'filed', state: 'done', item: item.id, from, to, options: [], ...more });
  const take = (id: number, rows: WireRow[]) => {
    for (const row of rows) if (row.state === 'done') apply(row, true);
    set(id, { rows: [...controls.list.find((one) => one.id === id)!.rows, ...rows] });
  };

  const check = fakeCheck({
    ...{ items, categories, prompted, moved, add, set, on: () => !!uses().dailyCheck, daily, nextRow: () => nextRow++ },
    one: (id) => controls.list.find((had) => had.id === id),
  });

  /** 把没分类的归一遍：一步看几条，最后建一个新分类 */
  function begin(said: string) {
    const all = categories().filter((one) => !one.source);
    const open = items().filter((one) => !one.trashed && categorySet(one.source) === null && !one.categories?.length);
    const countOf = (id: number) => items().filter((item) => item.categories?.includes(id)).length;
    const counts = all.map(({ id }) => ({ category: id, count: countOf(id) })).filter((one) => one.count);
    const title = '整理尚未归类的', fresh = open.filter((_, at) => at % 5 === 4);
    const id = add({ kind: 'sort', title, said, state: 'running', total: open.length, seen: 0, unsorted: open.length, counts, rows: [] });
    const steps = Array.from({ length: Math.ceil(open.length / TRIP) }, (_, at) => () => {
      const some = open.slice(at * TRIP, (at + 1) * TRIP).filter((one) => !fresh.includes(one));
      take(id, some.map((item, n) => (n === 3
        ? { ...filed(item, []), state: 'unsure', options: all.slice(0, 2).map((one) => placeOf(one, all)), why: '两边都沾一点' }
        : filed(item, [placeOf(all[(at + n) % all.length]!, all)], [], { why: '讲的就是这个' }))));
      set(id, { seen: Math.min((at + 1) * TRIP, open.length) });
    });
    const settle = () => {
      const made = { id: Math.max(0, ...categories().map((one) => one.id)) + 1, name: '出门走走', initials: 'cmzz', icon: null, parent: null, note: '路线、天气、带什么' };
      put({ categories: [...categories(), made] }, []);
      const place = { id: made.id, name: made.name }, { rows } = controls.list.find((one) => one.id === id)!;
      set(id, { rows: [...rows, { id: nextRow++, kind: 'made', state: 'done', place, from: [], to: [], options: [], why: made.note }] });
      take(id, fresh.map((item) => filed(item, [place])));
    };
    moved();
    return { id, title, total: open.length, steps, settle, end: (state: WireBatch['state']) => set(id, { state }) };
  }

  /** 点名改几条：说「标星」标上，别的放进头一个分类 */
  function change(said: string) {
    const all = categories(), star = said.includes('标星'), shelf = all[0]!, place = placeOf(shelf, all);
    const fits = (one: WireItem) => one.source === 'x' && !one.trashed && (star ? !one.starred : !one.categories?.includes(shelf.id));
    const some = items().filter(fits).slice(0, said.includes('这条') ? 1 : 4);
    const id = add({ kind: 'change', title: star ? '标星' : `放进「${shelf.name}」`, said, state: 'done', total: 0, seen: 0, unsorted: 0, counts: [], rows: [] });
    take(id, some.map((item) => (star ? { ...filed(item, []), kind: 'starred', on: true } : filed(item, [place]))));
    return id;
  }
  /** 改知识库、提示词的几处 */
  function edit(said: string, place: AssistantPlace) {
    const rows = spots.ask(said, place).map((one): WireRow => ({ ...one, id: nextRow++ })), first = rows[0]!;
    const title = `修改「${first.known?.name ?? first.prompt!.title}」`;
    const id = add({ kind: 'change', title, said, state: 'done', total: 0, seen: 0, unsorted: 0, counts: [], rows: [] });
    take(id, rows);
    return id;
  }
  const asks = (said: string, place: AssistantPlace) => spots.ask(said, place).length > 0;
  /** 照标注就地改。was 是动过的几处改以前的样子，撤这一句时照着放回去 */
  function redo(notes: readonly { row: number; text: string }[]) {
    const batch = controls.list.find((one) => one.rows.some((row) => row.id === notes[0]!.row))!, was: WireRow[] = [], said: string[] = [];
    const now = (id: number) => controls.list.find((one) => one.id === batch.id)!.rows.find((one) => one.id === id)!;
    const swap = (old: WireRow, next: WireRow) => {
      was.push(old);
      set(batch.id, { rows: controls.list.find((one) => one.id === batch.id)!.rows.map((one) => (one.id === old.id ? next : one)) });
    };
    for (const { row: id, text } of notes) {
      const row = now(id), known = row.known && spots.renote(row, text);
      if (known) {
        apply(row, false);
        if (known.state === 'done') apply(known, true);
        swap(row, known);
        said.push(known.state === 'done' ? `「${row.known!.name}」里的一句改为「${known.text}」` : `「${row.known!.name}」恢复为原来的写法`);
        continue;
      }
      const shelf = row.kind === 'filed' ? categories().find((one) => text.includes(one.name)) : undefined;
      if (row.item === undefined || !(shelf || text.includes('拿出来'))) continue;
      if (row.state === 'done') apply(row, false);
      const back = !shelf || idsOf(row.from).includes(shelf.id), to = shelf && placeOf(shelf, categories());
      const next: WireRow = back ? { ...row, note: text, ...(row.options.length ? { state: 'unsure', to: [] } : { state: 'undone' }) }
        : { ...row, note: text, state: 'done', to: [to!] };
      if (!back) apply(next, true);
      swap(row, next);
      said.push(`《${titleOf(row.item)}》：${shelf ? `放进了「${shelf.name}」` : '拿出来了，没有分类'}`);
    }
    // 新建的那一类搬空了，跟着没
    for (const row of batch.rows) if (row.kind === 'made' && row.state === 'done' && apply(row, false)) swap(row, { ...row, state: 'undone' });
    return { id: batch.id, said, was };
  }
  /** 撤那一句：放回标注以前的样子 */
  function unredo(id: number, was: readonly WireRow[]) {
    for (const old of was.toReversed()) {
      const { rows } = controls.list.find((one) => one.id === id)!, now = rows.find((one) => one.id === old.id)!;
      if (now.state === 'done') apply(now, false);
      if (old.state === 'done') apply(old, true);
      set(id, { rows: rows.map((one) => (one === now ? old : one)) });
    }
    moved();
  }
  const titleOf = (id: number) => items().find((one) => one.id === id)?.lead.replace(/\s+/g, ' ').slice(0, 24) ?? '';
  /** 标注的那一处是哪条收藏、哪一类 */
  const nameOf = (id: number) => {
    const row = controls.list.flatMap((one) => one.rows).find((one) => one.id === id);
    return row && (row.item === undefined ? (row.place?.name ?? row.known?.name ?? row.prompt?.title ?? '') : titleOf(row.item));
  };

  const summaryOf = (id: number) => {
    const batch = controls.list.find((one) => one.id === id);
    return batch && summary(batch);
  };
  /** 凭着原话改的 */
  const quotes = (id: number) => controls.list.find((one) => one.id === id)?.rows.some((one) => one.quote) ?? false;
  const undo = (id: number) => turn(id, undefined, false);
  const paths: readonly string[] = [...EDIT_PATHS, ...check.paths];
  return { controls, paths, answer, begin, change, edit, asks, redo, unredo, nameOf, summaryOf, quotes, undo };
}

// 一个方向下的条目：后台一回给一截（最多 200 条），分组的方向一组一组接着要；看到快到头了再要下一截。
// 知识库变了、过了零点，把要过的那些重要一遍，要齐了一起换上，画面上不先空一下。
import type { DirectionRef, EntryGroup, EntryList, EntryRow, Result, Shell } from '../../bridge';
import { onNewDay } from '../../shared';
import type { Ask, Asked } from './asked';

export interface Section {
  /** 不分组的是 null */
  name: string | null;
  total: number;
  rows: readonly EntryRow[];
}

export interface Listing {
  direction: DirectionRef;
  total: number;
  sections: readonly Section[];
  /** 全要完了 */
  complete: boolean;
}

export interface Pages extends Ask<Listing> {
  /** 接着要下一截 */
  more(): void;
  /** 一截接一截要到底（在页面上筛、查的时候，没要来的查不到） */
  all(): void;
}

export type FetchEntries = (offset: number, group?: string) => Promise<Result<EntryList>>;

const left = (sections: readonly Section[]) => sections.findIndex((one) => one.rows.length < one.total);

const made = (direction: DirectionRef, total: number, sections: readonly Section[]): Listing => ({
  direction,
  total,
  sections,
  complete: left(sections) < 0,
});

/** 接上新要来的一截：中间有新拆出来的，前一截末尾那几条会再来一回，只留一份 */
function joined(held: readonly EntryRow[], next: readonly EntryRow[]): readonly EntryRow[] {
  const have = new Set(held.map((row) => row.id));
  return [...held, ...next.filter((row) => !have.has(row.id))];
}

/** 从头要到第 i 组要够 want 条 */
async function filled(fetch: FetchEntries, section: Section, want: number): Promise<Section | Result<never>> {
  let { rows, total } = section;
  while (rows.length < Math.min(want, total)) {
    const result = await fetch(rows.length, section.name ?? undefined);
    if (!result.ok) return result;
    total = result.value.total;
    const grown = joined(rows, result.value.rows);
    // 没给出新的（正在删）：到这儿为止，不然要个没完
    if (grown.length === rows.length) total = rows.length;
    rows = grown;
  }
  return { name: section.name, total, rows };
}

const sectionsOf = (groups: readonly EntryGroup[]): readonly Section[] => groups.map((one) => ({ name: one.name, total: one.entries, rows: [] }));

export function createPages(shell: Pick<Shell, 'subscribe'>, fetch: FetchEntries, grouped: boolean): Pages {
  let state: Asked<Listing> = { phase: 'loading' };
  const listeners = new Set<() => void>();
  const set = (next: Asked<Listing>) => {
    state = next;
    for (const listener of listeners) listener();
  };
  /** 一次只做一件：要下一截、重要一遍排着来 */
  let busy = false;
  let dirty = false;
  let wanted = false;
  let everything = false;

  /** 照原来每一组要过多少（至少一截）重要一遍 */
  async function load(): Promise<void> {
    const held = state.phase === 'ready' ? state.value.sections : [];
    const first = await fetch(0);
    if (!first.ok) {
      if (state.phase !== 'ready') set({ phase: 'failed', offline: first.reason === 'offline', message: first.message });
      return;
    }
    const { direction, total, groups, rows } = first.value;
    const empty = grouped && groups?.length ? sectionsOf(groups) : [{ name: null, total, rows }];
    const out: Section[] = [];
    let reached = false;
    for (const section of empty) {
      const before = held.find((one) => one.name === section.name)?.rows.length ?? 0;
      // 头一回只把第一组的头一截要来，后面的看到了再要
      const want = before || (reached ? 0 : 1);
      reached = true;
      const done = await filled(fetch, section, want);
      if ('ok' in done) {
        if (state.phase !== 'ready') set({ phase: 'failed', offline: !done.ok && done.reason === 'offline', message: done.ok ? '' : done.message });
        return;
      }
      out.push(done);
    }
    set({ phase: 'ready', value: made(direction, total, out) });
  }

  async function next(): Promise<void> {
    if (state.phase !== 'ready') return;
    const { sections, direction, total } = state.value;
    const at = left(sections);
    if (at < 0) return;
    const section = sections[at]!;
    const done = await filled(fetch, section, section.rows.length + 1);
    // 没要到：留着手上这些，下回看到这儿再要
    if ('ok' in done) return void (everything = false);
    set({ phase: 'ready', value: made(direction, total, sections.map((one, i) => (i === at ? done : one))) });
  }

  async function run(): Promise<void> {
    if (busy) return;
    busy = true;
    while (dirty || wanted || (everything && state.phase === 'ready' && !state.value.complete)) {
      if (dirty) {
        dirty = false;
        await load();
      } else {
        wanted = false;
        await next();
      }
    }
    busy = false;
  }

  const again = () => {
    if (state.phase === 'failed') set({ phase: 'loading' });
    dirty = true;
    void run();
  };
  let online: boolean | null = null;
  let stale = false;
  const changed = () => {
    if (listeners.size) again();
    else stale = true;
  };
  shell.subscribe((event) => {
    if (event.type === 'kb') changed();
    if (event.type === 'agent') {
      if (event.online && online === false) changed();
      online = event.online;
    }
  });
  onNewDay(changed);
  again();
  return {
    get: () => state,
    subscribe(listener) {
      listeners.add(listener);
      if (stale) {
        stale = false;
        again();
      }
      return () => void listeners.delete(listener);
    },
    again,
    patch(change) {
      if (state.phase === 'ready') set({ phase: 'ready', value: change(state.value) });
    },
    more() {
      if (state.phase !== 'ready' || state.value.complete) return;
      wanted = true;
      void run();
    },
    all() {
      everything = true;
      void run();
    },
  };
}

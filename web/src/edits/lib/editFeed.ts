// 一批改动的底子：改了哪几处，和说到的那几条收藏。那几条对外就是一张列表（ItemsFeed）：在右边打开、标星、放进分类、移到废纸篓都照旧用。
// 正在归类的，后台看完一趟推一声，再要一遍；新说到的收藏拿齐了，和改动一起换上。撤、再改、点放哪都在这里做，没动成的几处提示条说一声。
// 一批一直是同一个底子：停在哪一格、展开了哪几组也记在这儿，退回来还是原样。每日检查那张单子（checkFeed.ts）每回都先问一声是哪一批：换了新的一批，底子还是这一个。
import type { EditBatch, EditDone, Item, Result, WindowShell } from '../../bridge';
import { createFeedCore, type ItemsFeed } from '../../item-list';
import { createStore, showToast } from '../../parts';
import { keepNote, settleNotes } from './notes';
import type { Tab } from './readEdits';

export interface EditView {
  tab: Tab;
  /** 展开了的几组 */
  open: ReadonlySet<string>;
}

export interface EditFeed extends ItemsFeed {
  /** 哪一批；一张检查单都还没有的是 0 */
  readonly id: number;
  /** 还没要到、没有这一批的是 null（snapshot 的 status、message 说为什么） */
  batch(): EditBatch | null;
  item(id: number): Item | undefined;
  again(): void;
  /** 撤掉、撤了的再改一次；rows 不写是整批 */
  undo(rows?: readonly number[]): Promise<void>;
  redo(rows?: readonly number[]): Promise<void>;
  /** 每日检查列的：这几处不改，以后也不再提；on 写 false 是又放回单子 */
  decline(rows: readonly number[], on: boolean): Promise<void>;
  /** 拿不准的放进哪一类；null 是又不放了 */
  pick(row: number, category: number | null): Promise<void>;
  readonly view: ReturnType<typeof createStore<EditView>>;
  /** 正看着它归的；归完了离开过，就不算了 */
  live(): boolean;
  /** 刚照标注改好的几处：页面滚过去、亮一下，看过就清掉 */
  readonly met: ReturnType<typeof createStore<readonly number[]>>;
  /** 把一条滚进眼里：页面摆好以后给 */
  reveal: ((id: number) => void) | null;
}

export type FeedShell = Pick<WindowShell, 'edits' | 'check' | 'lookup' | 'subscribe'>;
/** 是哪一批；还没有的是 null */
type Which = () => Promise<Result<number | null>>;

const made = new WeakMap<WindowShell['edits'], Map<number, EditFeed>>();

export function editFeed(shell: WindowShell, id: number): EditFeed {
  const feeds = made.get(shell.edits) ?? new Map<number, EditFeed>();
  made.set(shell.edits, feeds);
  const feed = feeds.get(id) ?? createEditFeed(shell, id);
  feeds.set(id, feed);
  return feed;
}

/** 按编号要收藏，一次最多这么多（后台的上限） */
const MOST = 3000;

export function createEditFeed(shell: FeedShell, of: number | Which): EditFeed {
  const which: Which = typeof of === 'number' ? async () => ({ ok: true, value: of }) : of;
  let batch: EditBatch | null = null, asking = false, again = false, whole = false, watching = false, live = false, off: (() => void) | undefined;
  const known = new Map<number, Item>(), met = createStore<readonly number[]>([]);
  const core = createFeedCore(shell as WindowShell, { items: [], start: 0, total: 0, counted: true, status: 'loading', held: null }, {
    all: () => void ask(true),
    ids: (ids) => void refresh(ids),
  });
  const wanted = (now: EditBatch) => [...new Set(now.rows.flatMap((one) => one.item ?? []))];

  /** 要这几条；要不到的（彻底删掉了）不再留着 */
  async function look(ids: readonly number[]) {
    for (let at = 0; at < ids.length; at += MOST) {
      const some = ids.slice(at, at + MOST), reply = await shell.lookup(some);
      if (!reply.ok) return;
      for (const one of some) known.delete(one);
      for (const one of reply.value) known.set(one.id, one);
    }
  }

  async function refresh(ids: Iterable<number>) {
    const moved = [...ids].filter((one) => known.has(one));
    if (!moved.length) return;
    await look(moved);
    if (batch) show(batch);
  }

  /** all：收藏也全部重要一遍（断了又连上） */
  async function ask(all = false) {
    whole ||= all;
    if (asking) return void (again = true);
    asking = true;
    do {
      again = false;
      const at = await which(), reply = at.ok && at.value !== null ? await shell.edits.one(at.value) : at;
      if (reply.ok) await take(reply.value as EditBatch | null);
      else {
        if (reply.reason === 'gone') batch = null;
        core.failed(reply);
      }
    } while (again);
    asking = false;
  }

  async function take(now: EditBatch | null) {
    if (!now) return show(now);
    const missing = wanted(now).filter((one) => whole || !known.has(one));
    whole = false;
    if (missing.length) await look(missing);
    show(now);
    const done = settleNotes(now);
    if (done.length) met.set(done);
  }

  function show(now: EditBatch | null) {
    batch = now;
    live ||= now?.state === 'running';
    const items = now ? wanted(now).flatMap((one) => known.get(one) ?? []) : [];
    core.set({ items, start: 0, total: items.length, counted: true, status: 'ready' });
  }

  async function turn(asked: Promise<Result<EditDone>>, what: string) {
    const reply = await asked;
    if (!reply.ok) return void showToast(`未能${what}：${reply.reason === 'offline' ? '无法连接后台' : reply.message}`, { icon: 'alert' });
    await take(reply.value.batch);
    const { length } = reply.value.kept;
    if (length) showToast(`${length} 处后来又有改动，保持原样`, { icon: 'info' });
  }

  const id = () => (typeof of === 'number' ? of : (batch?.id ?? 0));
  const feed: EditFeed = {
    get id() { return id(); },
    batch: () => batch,
    item: (one) => known.get(one),
    again: () => void ask(true),
    undo: (rows) => turn(shell.edits.undo(id(), rows), '撤销'),
    redo: (rows) => turn(shell.edits.redo(id(), rows), batch?.kind === 'check' ? '修改' : '再改一次'),
    decline: (rows, on) => turn(shell.check.decline(id(), rows, on), on ? '保存' : '放回单子'),
    pick: (row, category) => turn(shell.edits.pick(row, category), '放进分类'),
    view: createStore<EditView>({ tab: 'fit', open: new Set() }),
    live: () => live,
    met,
    reveal: null,
    ...core.shared,
    start() {
      if (watching) return;
      watching = true;
      core.shared.start();
      off = shell.subscribe((event) => void (event.type === 'assistant' && ask()));
    },
    stop() {
      watching = false;
      keepNote();
      met.set([]);
      // 归完了、人也离开了：再来照侧栏的先后排
      live = batch?.state === 'running';
      off?.();
      core.shared.stop();
    },
    // 全在这儿：看到哪都不用接着装
    viewing() {},
    goTo: (item) => Promise.resolve(known.has(item)),
    goToTime: () => Promise.resolve(null),
    cancel() {},
    // 移到废纸篓了，改过它的那一行还在
    drop(ids) {
      for (const one of ids) core.leaving.delete(one);
    },
  };
  return feed;
}

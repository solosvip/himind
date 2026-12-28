// 列表数据的底子，两种共用（搜索第 05 张起）：按时间一段段装的 itemsFeed.ts、按意思排好的 rankedFeed.ts。
// 管的是：装着的这一份和看它的人；详情开着的那条（hold）跟着换上新的；标的那一下先改装着的（patch）；没要到时留着上次的（failed）；
// 正在收起来的（leave、stay）；听后台——说哪几条变了、全部重取，断开后又连上（外框只说「后台在」，不知道连不上那会儿变了什么）。
// 怎么装、怎么按编号再要，由用它的那张传进来（wants），各自攒着、一次做一件。
import type { Item, Result, SemanticLooked, SemanticMedia, Shell } from '../../bridge';

export interface FeedState {
  /** 装着的这一段，从新到旧 */
  items: Item[];
  /** 这一段第一条在整张列表里排第几（从 0 数） */
  start: number;
  /** 整张列表一共几条；counted 是 false 时是「至少这么多」（搜索时还没数好） */
  total: number;
  /** 一共几条数好了没有（只有搜索时会是 false） */
  counted: boolean;
  /** loading：第一次还没要到；offline：后台没开；failed：后台开着但没要到 */
  status: 'loading' | 'ready' | 'offline' | 'failed';
  message?: string;
  /** 留着的那一条（详情开着的）：不管在不在这一段里；还没要到、删掉了是 null */
  held: Item | null;
  /** 按意思搜图片、视频（搜索第 07 张）：每条命中的那张图、那一秒（照编号找）；没比画面、画面排不上的不在里面 */
  hits?: ReadonlyMap<number, SemanticMedia>;
  /** 按意思搜：最像的也说不准是不是（列表最上面说一声） */
  near?: true;
  /** 按意思搜：一条够得上的都没有，查过几条（写在空状态里） */
  looked?: SemanticLooked;
}

export interface ItemsFeed {
  start(): void;
  stop(): void;
  subscribe(listener: () => void): () => void;
  snapshot(): FeedState;
  /** 列表眼下看到这一条（露在最上面的）：离这一段的边近了就往那头接着装 */
  viewing(id: number): void;
  /** 留着这一条（详情开着的）；null 是不留了。known 是窗口正摆着的那条：换了筛选、新的这份还没装到它时先用它，详情不关一下（待定第 152 张） */
  hold(id: number | null, known?: Item | null): void;
  /** 要去这一条：在这一段里马上说到了；不在就装以它为中心的一小段。删掉了、没要到、又要去别的了，说没到 */
  goTo(id: number): Promise<boolean>;
  /** 要去 until 之前存的最新那一条（时间轴上一段的开头）：说是哪一条；那一刻之前一条都没有、没要到、又要去别的了，是 null */
  goToTime(until: Date): Promise<number | null>;
  /** 不去了（换了页）：排着的说没到，还在路上的那一回回来了也不换上 */
  cancel(): void;
  /** 先把装着的这几条改成这样（标已读、标星的那一下），后台说它们变了时再按编号要回真的 */
  patch(ids: number[], change: Partial<Pick<Item, 'read' | 'starred' | 'withheld' | 'categories' | 'aiCategories' | 'maybeCategories' | 'reasons'>>): void;
  /** 这几条正在收起来（移到废纸篓、放回、彻底删除）：后台说它们变了、不该在这里了，也先留着，等 drop（收完）或 stay（没做成、撤销了） */
  leave(ids: readonly number[]): void;
  /** 不走了：照常算 */
  stay(ids: readonly number[]): void;
  /** 把这几条从装着的这一段里拿掉（收完的那一下），一共几条跟着少 */
  drop(ids: readonly number[]): void;
}

/** 用它的那张要做的（攒着，一次做一件） */
export interface FeedWants {
  /** 全部重取 */
  all(): void;
  /** 按编号再要这几条 */
  ids(ids: Iterable<number>): void;
}

export interface FeedCore {
  readonly state: FeedState;
  /** 详情开着的那条的编号；没开是 null */
  readonly heldId: number | null;
  /** 正在收起来的（leave）：收完之前不拿掉，不然收到一半一下子没了、下面的往上跳 */
  readonly leaving: Set<number>;
  /** 换上新的一段；留着的那条在这一段里就用这一段里的（新的） */
  set(next: Omit<FeedState, 'held'> & { held?: Item | null }): void;
  /** 没要到时列表留着上次的，不变空 */
  failed(result: Exclude<Result<unknown>, { ok: true }>): void;
  /** 对外那几样里两种一样的 */
  readonly shared: Pick<ItemsFeed, 'start' | 'stop' | 'subscribe' | 'snapshot' | 'patch' | 'leave' | 'stay' | 'hold'>;
}

export function createFeedCore(shell: Shell, initial: FeedState, wants: FeedWants): FeedCore {
  let state = initial;
  let heldId: number | null = null;
  const listeners = new Set<() => void>();
  const leaving = new Set<number>();
  let unsubscribe: (() => void) | null = null;
  /** 上次听说后台在不在（还没听说是 null） */
  let online: boolean | null = null;

  function set(next: Omit<FeedState, 'held'> & { held?: Item | null }) {
    const inside = heldId === null ? undefined : next.items.find((item) => item.id === heldId);
    const held = heldId === null ? null : (inside ?? (next.held !== undefined ? next.held : state.held?.id === heldId ? state.held : null));
    state = { ...next, held };
    for (const listener of listeners) listener();
  }

  function failed(result: Exclude<Result<unknown>, { ok: true }>) {
    set({ ...state, status: result.reason === 'offline' ? 'offline' : 'failed', message: result.message });
  }

  return {
    get state() {
      return state;
    },
    get heldId() {
      return heldId;
    },
    leaving,
    set,
    failed,
    shared: {
      start() {
        if (unsubscribe) return;
        wants.all();
        unsubscribe = shell.subscribe((event) => {
          if (event.type === 'changed') {
            if (event.ids === null) wants.all();
            else wants.ids(event.ids);
          }
          if (event.type !== 'agent') return;
          // 断开后又连上：全部重取；之前没要到的（后台没开、出错），后台在了也再要一次
          const reconnected = event.online && online === false;
          online = event.online;
          if (reconnected || (event.online && (state.status === 'offline' || state.status === 'failed'))) wants.all();
        });
      },
      stop() {
        unsubscribe?.();
        unsubscribe = null;
      },
      subscribe(listener) {
        listeners.add(listener);
        return () => listeners.delete(listener);
      },
      snapshot: () => state,
      patch(ids, change) {
        const asked = new Set(ids);
        const changed = (item: Item) => (asked.has(item.id) ? { ...item, ...change } : item);
        set({ ...state, items: state.items.map(changed), held: state.held ? changed(state.held) : null });
      },
      leave(ids) {
        for (const id of ids) leaving.add(id);
      },
      stay(ids) {
        for (const id of ids) leaving.delete(id);
      },
      hold(id, known) {
        if (id === heldId) return;
        heldId = id;
        const inside = id === null ? undefined : state.items.find((item) => item.id === id);
        set({ ...state, held: inside ?? (known?.id === id ? known : null) });
        if (id !== null && !inside && state.status !== 'loading') wants.ids([id]);
      },
    },
  };
}

// 列表里的数据（规格「列表与规模」）：几十万条不一次全要，只装一段（最多 WINDOW 条），记着这一段排第几、一共几条。
// 开起来装最新的一段。列表告诉这里眼下看到哪一条（viewing）：离这一段的边不到 EDGE 条、那头还有，就往那头接着要 MOVE 条、
// 另一头卸掉同样多（第 09 张工单第二段）。后台说哪几条变了：都在装着的这一段里，就按编号再要这几条换上（重新抓取、图片下好了，最常见）；
// 有不在这一段里的（新存的，或者这一段外面的变了，分不清），重装这一段：在最上面就装最新的，不在就以这一段中间那条为中心再装。
// 后台说「全部重取」、外框断开后又连上（外框只说「后台在」，不知道连不上那会儿变了什么，app/Sources/Shell/AgentWatch.swift），也重装。
// 详情开着的那条（hold）另外留着：滑出这一段也在，它变了只按编号再要它。
// 要去的那一条不在这一段里（↑↓ 从开着的那条接着走，goTo），装以它为中心的一小段（JUMP 条）；时间轴跳到某一段（goToTime），
// 装从那一刻往前存的一小段。先装一小段是为了快（几十毫秒，装满一段要几百毫秒）：列表看到它，自己往两头接着装满。
// 又要去别的了、换了页不去了（cancel），前一回装来的不换上。
// 一次只做一件：做的时候又来了变化，攒在一起，做完再做一次，不漏掉最新的那条。
// 只要未读、标星的（filter，第 12 张工单）：换筛选是换了一张列表，另起一个。这张列表里标了已读、取消星标的那几条原地留着
// （按编号再要的照样换上），重装这一段时才拿掉，和「邮件」一样，不在眼皮底下突然少一行。
// 只要一个分类里的（category，第 13 张工单）一样：另起一个；移出这个分类的那几条原地留着，重装时才拿掉。
// 标的那一下先改装着的这一份（patch），不等后台回话：星星一点就亮，放进分类的按钮一点就变色。
// 搜索（search，第 18 张工单）：后台回的一段里不写一共几条（常见的词数一遍要几百毫秒，不挡第一屏），每回重装这一段后另外数（counts），
// 数好之前一共几条是「至少这么多」（counted 是 false，工具栏先不写条数）；装到头了（回来的比要的少）就知道正好几条。
// 只要一个作者的（author，第 14 张工单）：作者页按发布时间从新到旧排（和后台一样），时间轴跳到一刻也照发布时间。
// 只要废纸篓里的（trash，第 15 张工单）：废纸篓那一页另起一个。放进废纸篓、放回、彻底删除的那几条马上从这张列表里拿掉（drop；不像标已读那样原地留着：
// 它已经不在这里了）；后台说它们变了时，拿掉过的又该在这里了（撤销），重装这一段，它回到原来的位置。
import { binOf, type Binned, type Filter, type Item, type Page, type Position, type SearchFilter, type SemanticWhat, type Shell } from '../../bridge';
import { createFeedCore, type FeedState, type ItemsFeed } from './feedCore';

export type { FeedState, ItemsFeed } from './feedCore';

/** 一次最多装几条（规格「列表与规模」：平均每条约 300 像素，约 90 万像素高，离浏览器能画的高度上限很远） */
export const WINDOW = 3000;
/** 看到离这一段的边不到这么多条时，往那头接着装 */
export const EDGE = 600;
/** 接着装一次装几条（另一头卸掉同样多） */
export const MOVE = 1000;
/** 跳过去时先装几条 */
export const JUMP = 50;

/** 一张列表只要哪些：只要未读、标星的，只要一个分类里的，只要一个作者的（都不写是这个来源的全部） */
export interface FeedScope {
  filter?: Filter;
  /** 'none' 是尚未归类（待定第 31 张） */
  category?: number | 'none';
  author?: string;
  /** 废纸篓那一页 */
  trash?: Binned;
  /** 搜索结果（第 18 张工单）：按保存时间排，写了作者也是 */
  search?: SearchFilter;
  /** 文件按文件名排（第 33 张工单，A 到 Z、中文按拼音）；不写是按时间 */
  order?: 'name';
  /** 按意思搜（搜索第 05 张）：写了字时是后台排好的一串（rankedFeed.ts），不按时间、没有时间轴；comments 是含评论，what 是搜什么（第 07 张） */
  meaning?: { comments: boolean; what: SemanticWhat };
}

/** 是不是后台排好的那种（按意思搜、写了字）：没有时间轴 */
export const ranked = (scope: FeedScope) => scope.meaning !== undefined && !!scope.search?.q?.trim();

/** 按文件名排时的先后（和后台、访达一样：中文按拼音，数字按大小） */
export const byName = (a: Item, b: Item) => (a.file?.name ?? a.lead).localeCompare(b.file?.name ?? b.lead, 'zh-Hans-CN', { numeric: true }) || b.id - a.id;

/** 这张列表按哪个时间排：作者页按发布时间，别的按保存时间 */
export const orderTime = (scope: FeedScope) => (scope.author === undefined || scope.search ? savedTime : publishedTime);
const savedTime = (item: Item) => item.savedAt;
const publishedTime = (item: Item) => item.publishedAt;

/** 要跳去哪：在装着的这一段里找得到就不装（inside），找不到装 at 那一小段，装来的里面哪一条是要去的（landed） */
interface Jump {
  key: string;
  /** 第几回要去 */
  turn: number;
  at: Position;
  inside(): number | null;
  landed(items: Item[]): number | null;
  done: Array<(id: number | null) => void>;
}

/** 往哪头接着装，接在哪一条后面（这一段挪过了，边就不是它了，这一回不做） */
interface Slide {
  toward: 'newer' | 'older';
  edge: number;
}

export function createTimeFeed(shell: Shell, source: string | undefined, scope: FeedScope = {}): ItemsFeed {
  const { filter, category, author, search, order } = scope;
  const trash = scope.trash || undefined;
  const asked = { source, filter, category, author, trash, search, order };
  /** 这一条在不在这张列表里该有的地方（废纸篓、归档那一页各只要自己的，别的只要还在墙上的） */
  const belongs = (item: Item) => binOf(item) === (trash ?? false);
  const timeOf = orderTime(scope);
  /** 列表的顺序：时间晚的在前，同一刻的编号大的在前 */
  const newerFirst = order === 'name' ? byName : (a: Item, b: Item) => timeOf(b).getTime() - timeOf(a).getTime() || b.id - a.id;
  const core = createFeedCore(shell, { items: [], start: 0, total: 0, counted: !search?.q?.trim(), status: 'loading', held: null }, {
    all() {
      wantAll = true;
      kick();
    },
    ids(ids) {
      for (const id of ids) wantIds.add(id);
      kick();
    },
  });
  /** 第几回数一共几条（搜索时）：重装了又数一回，前一回回来晚了不算 */
  let countTurn = 0;
  /** 攒着要做的：重装这一段、按编号再要的、接着装 */
  let wantAll = false;
  const wantIds = new Set<number>();
  let wantSlide: Slide | null = null;
  let running = false;
  /** 列表最近一次说看到的那条 */
  let seenId: number | null = null;
  /** 要跳去的，和等着它装好的 */
  let wantJump: Jump | null = null;
  /** 一共要去过几回：又要去别的了（哪怕就在装着的这一段里），还在路上的那一回作废 */
  let turns = 0;
  /** 自己拿掉的（drop）：后台说它们变了时不算新来的，按编号问一下就行；又该在这里了（撤销）才重装 */
  const dropped = new Set<number>();

  function kick() {
    if (!running) void work();
  }

  async function work() {
    running = true;
    while (wantAll || wantJump || wantIds.size > 0 || wantSlide) {
      if (wantAll) {
        wantAll = false;
        await reload();
      } else if (wantJump) {
        const want = wantJump;
        wantJump = null;
        const found = await jump(want);
        for (const done of want.done) done(found);
      } else if (wantIds.size > 0) {
        const ids = [...wantIds];
        wantIds.clear();
        await update(ids);
      } else if (wantSlide) {
        const slide = wantSlide;
        wantSlide = null;
        await move(slide);
      }
    }
    running = false;
  }

  const here = () => new Set(core.state.items.map((item) => item.id));

  async function reload() {
    // 按编号攒着的也都重要了（留着的那条不在这一段里时，下面另外再要它）
    wantIds.clear();
    const middle = core.state.start > 0 ? core.state.items[Math.floor(core.state.items.length / 2)] : undefined;
    let result = await shell.page({ ...asked, limit: WINDOW, at: middle ? { around: middle.id } : undefined });
    // 中间那条已经没有了：回到最新的
    if (!result.ok && result.reason === 'gone') result = await shell.page({ ...asked, limit: WINDOW });
    if (!result.ok) return core.failed(result);
    core.set(loaded(result.value, WINDOW));
    if (result.value.total === null) void count();
    if (core.heldId !== null && !here().has(core.heldId)) await update([core.heldId], true);
  }

  /** 搜索时另外数一共几条（不挡着别的：数好了换上） */
  async function count() {
    countTurn += 1;
    const turn = countTurn;
    const result = await shell.counts({ ...asked, edges: [] });
    if (turn !== countTurn || !result.ok) return;
    core.set({ ...core.state, total: Math.max(result.value.total, core.state.start + core.state.items.length), counted: true });
  }

  /** 要了 limit 条回来这一段，一共几条：后台数了用它的；没数（搜索）时，回来的比要的少就是到头了、正好这么多；
   *  不然数好过的还对得上就留着，对不上（变多了）或没数好，就是「至少还有一条」 */
  function loaded(page: Page, limit: number): Omit<FeedState, 'held'> {
    const base = { items: page.items, start: page.start, status: 'ready' as const };
    if (page.total !== null) return { ...base, total: page.total, counted: true };
    const end = page.start + page.items.length;
    if (page.items.length < limit) return { ...base, total: end, counted: true };
    return core.state.counted && core.state.total >= end ? { ...base, total: core.state.total, counted: true } : { ...base, total: end + 1, counted: false };
  }

  async function jump(want: Jump): Promise<number | null> {
    const inside = want.inside();
    if (inside !== null) return inside;
    const result = await shell.page({ ...asked, limit: JUMP, at: want.at });
    // 回话到之前又要去别的了：这一段不换，免得列表先跳到这里再跳到那里
    if (want.turn !== turns) return null;
    if (!result.ok) {
      if (result.reason !== 'gone') core.failed(result);
      return null;
    }
    const found = want.landed(result.value.items);
    if (found !== null) core.set(loaded(result.value, JUMP));
    return found;
  }

  /** 排进去跳；同一个地方又要一次，等同一回；要去别的了（哪怕就在装着的这一段里），排着的说没到、还在路上的作废 */
  function queue(want: Omit<Jump, 'done' | 'turn'>): Promise<number | null> {
    turns += 1;
    const turn = turns;
    const waiting = wantJump;
    const inside = want.inside();
    if (inside !== null) {
      wantJump = null;
      for (const done of waiting?.done ?? []) done(null);
      return Promise.resolve(inside);
    }
    return new Promise((resolve) => {
      if (waiting?.key === want.key) wantJump = { ...want, turn, done: [...waiting.done, resolve] };
      else {
        for (const done of waiting?.done ?? []) done(null);
        wantJump = { ...want, turn, done: [resolve] };
      }
      kick();
    });
  }

  /** 按编号再要的那份不带搜到的那句（Item.snippet 只在搜索的回话里有，待定第 44 张）：换上时留着原来的（防：搜索结果打开第一条、标成读过，它下面那句就没了） */
  function keepSnippet(next: Item, was: Item): Item {
    return next.snippet === undefined && was.snippet !== undefined ? { ...next, snippet: was.snippet } : next;
  }

  /** until 之前存的最新那一条在装着的这一段里找得到吗：这一段里它前面那条（更新的）存在 until 或之后，或者这一段就是从最新的开始 */
  function headBefore(until: Date): number | null {
    const at = core.state.items.findIndex((one) => timeOf(one) < until);
    if (at < 0 || (at === 0 && core.state.start > 0)) return null;
    return core.state.items[at]!.id;
  }

  /** recounted：这一段刚重装过、一共几条是新数的，开着的那条不在了也已经算进去了（防：归档那一页开着一条、全放回去以后写成「-1」） */
  async function update(ids: number[], recounted = false) {
    const before = here();
    if (!ids.every((id) => before.has(id) || id === core.heldId || dropped.has(id))) return reload();
    const result = await shell.lookup(ids);
    if (!result.ok) return core.failed(result);
    // 照回话到时的这一段算，不照问之前的：等回话的这会儿，收完的行可能已经拿掉了（drop）——
    // 撤销移到废纸篓时正好撞上，照问之前的算会以为它还在、不重装，列表少画一行（待定第 121 张）
    const inside = here();
    // 重新抓取不改保存时间，换上以后还在原来的位置；再要时已经没有了的（彻底删掉了）、挪进挪出废纸篓的拿掉
    const fresh = new Map(result.value.filter(belongs).map((item) => [item.id, item]));
    for (const id of ids) dropped.delete(id);
    // 拿掉过的又该在这里了（撤销了移到废纸篓）：重装这一段，它回到原来的位置
    if ([...fresh.keys()].some((id) => !inside.has(id) && id !== core.heldId)) return reload();
    const asked = new Set(ids);
    const items = core.state.items.flatMap((item) => {
      if (!asked.has(item.id)) return [item];
      const next = fresh.get(item.id);
      return next ? [keepSnippet(next, item)] : core.leaving.has(item.id) ? [item] : [];
    });
    const stays = (id: number) => fresh.has(id) || core.leaving.has(id);
    const heldGone = core.heldId !== null && asked.has(core.heldId) && !inside.has(core.heldId) && !stays(core.heldId) && core.state.held !== null;
    const removed = core.state.items.length - items.length + (heldGone && !recounted ? 1 : 0);
    const heldNext = core.heldId === null ? undefined : fresh.get(core.heldId);
    const held = core.heldId !== null && asked.has(core.heldId) ? ((heldNext && core.state.held ? keepSnippet(heldNext, core.state.held) : heldNext) ?? (core.leaving.has(core.heldId) ? core.state.held : null)) : undefined;
    core.set({ items: items.sort(newerFirst), start: core.state.start, total: core.state.total - removed, counted: core.state.counted, status: 'ready', held });
  }

  async function move({ toward, edge }: Slide) {
    const now = toward === 'older' ? core.state.items.at(-1) : core.state.items[0];
    if (now?.id !== edge) return;
    const result = await shell.page({ ...asked, limit: MOVE, at: toward === 'older' ? { before: edge } : { after: edge } });
    if (!result.ok) return result.reason === 'gone' ? reload() : core.failed(result);
    const { items, start } = result.value;
    // 往下装的回来的比要的少就到头了；往上装的少了只是到了最上面，一共几条照旧
    const { total, counted } = toward === 'older' || result.value.total !== null ? loaded(result.value, MOVE) : core.state;
    let next: Omit<FeedState, 'held'>;
    if (toward === 'older') {
      const all = [...core.state.items, ...items];
      const drop = Math.max(0, all.length - WINDOW);
      next = { items: all.slice(drop), start: start - core.state.items.length + drop, total, counted, status: 'ready' };
    } else {
      next = { items: [...items, ...core.state.items].slice(0, WINDOW), start, total, counted, status: 'ready' };
    }
    // 回话到之前人又滚回了另一头：要卸掉的那头里有眼下看到的那条，这一回不做（卸掉了画面就跳到别处）。
    // 眼下那条离另一头的边近了的话，列表说看到它时已经攒了往那头接着装的一回，接着做
    const seen = (list: Item[]) => list.some((item) => item.id === seenId);
    if (seenId !== null && seen(core.state.items) && !seen(next.items)) return;
    core.set(next);
  }

  return {
    ...core.shared,
    viewing(id) {
      seenId = id;
      const at = core.state.items.findIndex((item) => item.id === id);
      if (at < 0) return;
      const first = core.state.items[0];
      const last = core.state.items.at(-1);
      let slide: Slide | null = null;
      if (at < EDGE && core.state.start > 0 && first) slide = { toward: 'newer', edge: first.id };
      else if (core.state.items.length - at < EDGE && core.state.start + core.state.items.length < core.state.total && last) slide = { toward: 'older', edge: last.id };
      if (!slide || (wantSlide?.toward === slide.toward && wantSlide.edge === slide.edge)) return;
      wantSlide = slide;
      kick();
    },
    goTo(id) {
      const has = (items: Item[]) => (items.some((one) => one.id === id) ? id : null);
      return queue({ key: `id:${id}`, at: { around: id }, inside: () => has(core.state.items), landed: has }).then((found) => found !== null);
    },
    goToTime(until) {
      return queue({ key: `until:${until.getTime()}`, at: { until }, inside: () => headBefore(until), landed: (items) => items[0]?.id ?? null });
    },
    cancel() {
      turns += 1;
      const waiting = wantJump;
      wantJump = null;
      for (const done of waiting?.done ?? []) done(null);
    },
    drop(ids) {
      const gone = new Set(ids);
      for (const id of ids) {
        core.leaving.delete(id);
        dropped.add(id);
      }
      const items = core.state.items.filter((item) => !gone.has(item.id));
      const held = core.state.held && gone.has(core.state.held.id) ? null : core.state.held;
      core.set({ ...core.state, items, total: Math.max(0, core.state.total - (core.state.items.length - items.length)), held });
    },
  };
}

/** 编号是 id 的那一条：在装着的这一段里，或者是留着的那条（详情刚打开、还没 hold 时也找得到这一段里的）；都不在是 null */
export function findItem(state: FeedState, id: number | null): Item | null {
  if (id === null) return null;
  return state.items.find((item) => item.id === id) ?? (state.held?.id === id ? state.held : null);
}


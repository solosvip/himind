// 废纸篓和撤销（第 1 段第 15 张工单，照新原型 行为.js 的 trash、purge、nextOpen、undone）：
// - 移到废纸篓（⌘⌫、菜单、拖到侧栏的废纸篓上）不弹确认：那几行先收起来（高度、透明度到 0），同时让后台放；后台说放好了，马上记撤销、
//   出提示条「已把「…」移到废纸篓」带撤销（马上按 ⌘Z 也撤得了），收完从列表里拿掉（收的时候列表留着它，不一下子没了）。
//   归档 GitHub 项目（第 14 张）也是这样收，恢复和放回是同一条路。
//   没放成马上放回来（不等收完），提示条说为什么；还没收完就撤销了，也马上放回来。从废纸篓放回一样。
// - 拿走的里面有详情开着的那条：详情换成它下面一条（下面没了换上面一条），和邮件一样，右边不一下子空掉；撤销时原来那条再打开。
//   详情关着、只是选着的：灰块挪到下一条。
// - 彻底删除只在废纸篓里有（⌘⌫、行上和详情里的按钮、菜单、「清空」）：先弹确认框，删了就找不回来，⌘Z 也撤销不了。全应用只有这一处要确认。
// - ⌘Z、菜单栏「编辑 › 撤销」：撤最近一步（undo 模块，和提示条上的「撤销」同一份），提示条「已撤销：…」；
//   撤回来的那条不在眼前这张列表里（在废纸篓里、在别的页），带「查看」。一步都没有了不出声；没撤成说为什么。
// - 正在收起的那几条不再做一遍（连按两下 ⌘⌫）；别的照样能做，不被前一下挡住。换了页就不再挡：那几行已经不在眼前，
//   扔进废纸篓马上去废纸篓点「放回」要放得回来（2026-11-19 CI 上抓到：收起还没走完就去放回，这一下被悄悄吞了，什么反应都没有）。
// - 这样拿走（take）也给尚未归类那一页用：放进分类的那几条一样收起、离开列表、选中挪到下一条，撤销时放回来（待定第 31 张，useFiling）。
import { useEffect, useRef } from 'react';
import { binOf, type Binned, type Filter, type Item, type Result, type Shell, type Undoable } from '../../bridge';
import type { IconName } from '../../icons';
import type { ItemsFeed } from '../../item-list';
import { ARCHIVE, navGo, navOpen, TRASH, type NavState } from '../../nav';
import { animate, askConfirm, showToast, tokenMs, tokenText } from '../../parts';
import { sourceById } from '../../sources';
import { nameOf, recordUndo, undoFromToast, undoLatest } from '../../undo';

export interface TrashInput {
  shell: Shell;
  feed: ItemsFeed;
  nav: NavState;
  /** 这一页（pageKey）：收完时已经换了页，就不动列表和详情 */
  here: string;
  /** 这张列表只要哪些（撤回来的那条在不在眼前这张列表里）；category 是这个分类连它的子分类 */
  view: { source: string; listed: boolean; trash: Binned; filter?: Filter; category?: readonly number[] | 'none'; author?: string };
  browse: { selectedId: number | null; open(id: number): void; select(id: number | null): void };
  closeDetail(): void;
}

/** 这几行收起来；cancel 是放回来，done 是收完 */
function fold(ids: readonly number[]) {
  const rows = ids.flatMap((id) => [...document.querySelectorAll<HTMLElement>(`.list-pane [data-item-id="${id}"]`)]);
  const timing = { duration: tokenMs('--t-control'), easing: tokenText('--ease-out'), fill: 'forwards' as const };
  const runs = rows.map((row) => {
    const { paddingTop, paddingBottom } = getComputedStyle(row);
    const from = { opacity: 1, height: `${row.offsetHeight}px`, paddingTop, paddingBottom, boxSizing: 'border-box', overflow: 'hidden' };
    return animate(row, [from, { ...from, opacity: 0, height: '0px', paddingTop: '0px', paddingBottom: '0px' }], timing);
  });
  return { done: Promise.all(runs.map((run) => run.finished.catch(() => undefined))), cancel: () => runs.forEach((run) => run.cancel()) };
}

const why = (result: Exclude<Result<unknown>, { ok: true }>) => (result.reason === 'offline' ? '无法连接后台' : result.message);

/** 撤销时要做的 */
type Back = () => void;

/** 拿走几条：收起来、让后台做（send）；做成了交给 done（记撤销、出提示条），收完从列表里拿掉、详情换一条；没做成放回来，提示条写 failed 和为什么 */
export type Take = <T>(items: readonly Item[], send: () => Promise<Result<T>>, failed: string, done?: (value: T, back: Back) => void) => Promise<void>;

/** 一回拿走（移到废纸篓、放回、彻底删除）：left 是已经换了页，wake 叫醒还在等收完的那一步 */
interface Flight {
  left: boolean;
  wake(): void;
  woken: Promise<void>;
}

function newFlight(): Flight {
  const one = { left: false } as Flight;
  one.woken = new Promise<void>((resolve) => (one.wake = resolve));
  return one;
}

export function useTrash(input: TrashInput) {
  const latest = useRef(input);
  latest.current = input;
  const { shell } = input;
  /** 正在收起、等后台回话的：哪一条 → 那一回 */
  const flying = useRef(new Map<number, Flight>());
  // 换页：那一页还没收完的都算走了——放开（别的页上能接着做它们）、不再等收完、收完也不动列表。
  // 光比 pageKey 不够：去废纸篓再回来，pageKey 和原来一样，分不出中间走没走过
  useEffect(() => {
    const map = flying.current;
    return () => {
      for (const one of new Set(map.values())) {
        one.left = true;
        one.wake();
      }
      map.clear();
    };
  }, [input.here]);

  /** 拿走这几条以后详情、灰块去哪；回的 reopen 是撤销时再打开原来那条（详情开着的才有；还没换走时打开它什么都不变） */
  function leaving(ids: readonly number[]) {
    const { nav, browse, feed, here } = latest.current;
    const current = nav.detail ?? browse.selectedId;
    if (current === null || !ids.includes(current)) return { go: () => {}, reopen: undefined };
    const rows = feed.snapshot().items;
    const at = rows.findIndex((one) => one.id === current);
    const rest = (one: Item) => !ids.includes(one.id);
    const next = (at < 0 ? undefined : rows.slice(at + 1).find(rest)) ?? rows.slice(0, Math.max(at, 0)).reverse().find(rest);
    const opened = nav.detail !== null;
    return {
      go: () => {
        const now = latest.current;
        if (!opened) now.browse.select(next?.id ?? null);
        else if (next) now.browse.open(next.id);
        else now.closeDetail();
      },
      reopen: opened ? () => latest.current.here === here && latest.current.browse.open(current) : undefined,
    };
  }

  /** 收起来、让后台做；做成了马上交给 done（记撤销、出提示条；它回的 undo 是撤销时要做的），收完从列表里拿掉、详情换一条；
   *  没做成马上放回来、提示条说为什么 */
  async function take<T>(items: readonly Item[], send: () => Promise<Result<T>>, failed: string, done?: (value: T, back: Back) => void) {
    const ids = items.map((item) => item.id);
    if (ids.some((id) => flying.current.has(id))) return;
    const one = newFlight();
    for (const id of ids) flying.current.set(id, one);
    try {
      await taking(ids, one, send, failed, done);
    } finally {
      for (const id of ids) if (flying.current.get(id) === one) flying.current.delete(id);
    }
  }

  async function taking<T>(ids: number[], one: Flight, send: () => Promise<Result<T>>, failed: string, done?: (value: T, back: Back) => void) {
    const { here: page, feed } = latest.current;
    const after = leaving(ids);
    const folding = fold(ids);
    feed.leave(ids);
    const result = await send();
    if (!result.ok) {
      folding.cancel();
      feed.stay(ids);
      showToast(`${failed}：${why(result)}`, { icon: 'alert' });
      return;
    }
    let undone = false;
    // 撤销了：还在收就放回来；收完了（已经拿掉了）列表自己重装、它回到原来的位置。详情开着的那条再打开
    done?.(result.value, () => {
      undone = true;
      folding.cancel();
      feed.stay(ids);
      after.reopen?.();
    });
    await Promise.race([folding.done, one.woken]);
    // 走了：收起停下、那几行放回原样（换页后列表要是还用着这几行，不留一行收成 0 高的）
    if (one.left) folding.cancel();
    if (undone || one.left || latest.current.here !== page) return;
    after.go();
    feed.drop(ids);
  }

  /** 移到废纸篓；back 是从废纸篓放回 */
  async function trash(items: readonly Item[], back: boolean) {
    if (!items.length) return;
    const what = nameOf(items);
    const send = () => shell.trash(items.map((item) => item.id), !back);
    if (!back) return put(items, send, { label: `移到废纸篓${what}`, failed: '移到废纸篓失败', done: `已将${what}移到废纸篓`, icon: 'trash' });
    if (items.every((item) => item.archived)) return put(items, send, { label: `恢复${what}`, failed: '恢复失败', done: `已恢复${what}`, icon: 'undo' });
    await put(items, send, { label: `从废纸篓放回${what}`, failed: '放回失败', done: `已将${what}从废纸篓放回`, icon: 'undo' });
  }

  /** 归档几个 GitHub 项目 */
  async function archive(items: readonly Item[]) {
    if (!items.length) return;
    const what = nameOf(items);
    await put(items, () => shell.archive(items.map((item) => item.id)), { label: `归档${what}`, failed: '归档失败', done: `已归档${what}`, icon: 'archive' });
  }

  /** 收走、放回这几条：记一步撤销，提示条上带「撤销」 */
  async function put(
    items: readonly Item[],
    send: () => Promise<Result<Undoable<number[]>>>,
    words: { label: string; failed: string; done: string; icon: IconName },
  ) {
    await take(items, send, words.failed, (value, after) => {
      const entry = recordUndo({ label: words.label, items: items.map((item) => item.id), steps: [value.undo], after });
      showToast(words.done, { icon: words.icon, actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
    });
  }

  /** 彻底删除这几条（先确认） */
  async function purge(items: readonly Item[]) {
    if (!items.length) return;
    const n = items.length;
    const yes = await askConfirm({ title: n > 1 ? `彻底删除这 ${n} 条内容？` : '彻底删除这条内容？', detail: '删除后无法恢复，也不能用 ⌘Z 撤销。' });
    if (yes) await take(items, () => shell.purge({ ids: items.map((item) => item.id) }), '删除失败');
  }

  /** 清空这个来源的废纸篓（先确认）：装着的都收起来 */
  async function empty() {
    const { feed, view } = latest.current;
    const { items, total } = feed.snapshot();
    if (total === 0) return;
    const name = sourceById(view.source)?.name ?? view.source;
    const yes = await askConfirm({
      title: `清空 ${name} 的废纸篓？`,
      facts: [['将彻底删除', `${total.toLocaleString('en-US')} 条`]],
      detail: '删除后无法恢复，也不能用 ⌘Z 撤销。',
      confirmLabel: '清空废纸篓',
    });
    if (yes) await take(items, () => shell.purge({ source: view.source }), '清空失败');
  }

  /** 撤回来的里面，不在眼前这张列表里的第一条（去看看去哪） */
  async function elsewhere(ids: readonly number[]): Promise<Item | null> {
    if (!ids.length) return null;
    const found = await shell.lookup([...ids]);
    if (!found.ok) return null;
    const { source, listed, trash, filter, category, author } = latest.current.view;
    const fits = (item: Item) =>
      listed &&
      item.source === source &&
      binOf(item) === trash &&
      (category === undefined || (category === 'none' ? item.categories.length === 0 : item.categories.some((id) => category.includes(id)))) &&
      (author === undefined || item.authorId === author) &&
      (filter === undefined || (filter === 'unread' ? !item.read : item.starred));
    return found.value.find((item) => !fits(item)) ?? null;
  }

  /** ⌘Z：撤最近一步 */
  async function undo() {
    const outcome = await undoLatest(shell);
    if (!outcome) return;
    if (!outcome.ok) {
      showToast(`撤销失败：${outcome.message}`, { icon: 'alert' });
      return;
    }
    const away = await elsewhere(outcome.entry.items.filter((id) => outcome.undone.changed.includes(id)));
    const see = away && {
      label: '查看',
      onClick: () => {
        navGo({ source: away.source, path: away.archived ? [ARCHIVE] : away.trashed ? [TRASH] : [] });
        navOpen(away.id);
      },
    };
    showToast(`已撤销：${outcome.entry.label}${outcome.note ? `，${outcome.note}` : ''}`, { icon: 'retry', actions: see ? [see] : [] });
  }

  return { trash, archive, purge, empty, undo, take: take as Take };
}

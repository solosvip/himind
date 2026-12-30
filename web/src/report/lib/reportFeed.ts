// 一份报告的底子：正文，和凭它写的那几条收藏。那几条对外就是一张列表（ItemsFeed）：在右边打开、标星、放进分类、移到废纸篓都照旧用。
// 正在写的，隔一会儿看一眼写到哪了；写好、停下，后台会推一声。一份报告一直是同一个底子：退回来马上有上回看到的，再去要新的。
import type { Item, Report, WindowShell } from '../../bridge';
import { createFeedCore, type ItemsFeed } from '../../item-list';

export interface ReportFeed extends ItemsFeed {
  readonly id: number;
  /** 还没要到、没有这一份的是 null（snapshot 的 status、message 说为什么） */
  report(): Report | null;
  /** 重新要一回 */
  again(): void;
}

type FeedShell = Pick<WindowShell, 'reports' | 'subscribe'>;

/** 正在写的，隔多久看一眼写到哪了 */
const PEEK_MS = 500;
const made = new WeakMap<WindowShell['reports'], Map<number, ReportFeed>>();

export function reportFeed(shell: WindowShell, id: number): ReportFeed {
  const feeds = made.get(shell.reports) ?? new Map<number, ReportFeed>();
  made.set(shell.reports, feeds);
  const feed = feeds.get(id) ?? createReportFeed(shell, id);
  feeds.set(id, feed);
  return feed;
}

/** 没变的照用手里的：正在写的每半秒来一份，写好的那几块不用跟着重画 */
const same = (was: unknown, now: unknown) => JSON.stringify(was) === JSON.stringify(now);
function keptList<T>(was: readonly T[], now: readonly T[]): T[] {
  const next = now.map((one, at) => (same(was[at], one) ? was[at]! : one));
  return was.length === next.length && next.every((one, at) => one === was[at]) ? (was as T[]) : next;
}

export function createReportFeed(shell: FeedShell, id: number): ReportFeed {
  let report: Report | null = null, asking = false, again = false, watching = false;
  let peeking: ReturnType<typeof setInterval> | undefined, off: (() => void) | undefined;
  const core = createFeedCore(shell as WindowShell, { items: [], start: 0, total: 0, counted: true, status: 'loading', held: null }, {
    all: () => void ask(),
    ids(ids) {
      const moved = new Set(ids);
      if (report?.sources.some((one) => one.id !== null && moved.has(one.id))) void ask();
    },
  });

  async function ask() {
    if (asking) return void (again = true);
    asking = true;
    do {
      again = false;
      const reply = await shell.reports.one(id);
      if (reply.ok) take(reply.value);
      else {
        if (reply.reason === 'gone') report = null;
        core.failed(reply);
      }
    } while (again);
    asking = false;
    watch();
  }

  function take(now: Report) {
    if (report && core.state.status === 'ready' && same(report, now)) return;
    report = { ...now, blocks: keptList(report?.blocks ?? [], now.blocks), sources: keptList(report?.sources ?? [], now.sources) };
    const items = report.sources.flatMap((one): Item[] => (one.item ? [one.item] : []));
    core.set({ items, start: 0, total: items.length, counted: true, status: 'ready' });
  }

  function watch() {
    const on = watching && report?.state === 'writing';
    if (on) peeking ??= setInterval(() => void ask(), PEEK_MS);
    else {
      clearInterval(peeking);
      peeking = undefined;
    }
  }

  return {
    id,
    report: () => report,
    again: () => void ask(),
    ...core.shared,
    start() {
      if (watching) return;
      watching = true;
      core.shared.start();
      off = shell.subscribe((event) => void (event.type === 'assistant' && ask()));
      watch();
    },
    stop() {
      watching = false;
      off?.();
      core.shared.stop();
      watch();
    },
    // 全在这儿：看到哪都不用接着装
    viewing() {},
    goTo: (item) => Promise.resolve(core.state.items.some((one) => one.id === item)),
    goToTime: () => Promise.resolve(null),
    cancel() {},
    // 收藏没了，报告里写着它的那一行还在
    drop(ids) {
      for (const one of ids) core.leaving.delete(one);
    },
  };
}

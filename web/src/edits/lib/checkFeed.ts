// 每日检查那张单子（助手第 09 张），一扇窗口一份：checkData 是现在什么样（选没选模型、正不正在看、几处等用户点），侧栏那个数看它；
// checkFeed 是单子上的一处处和说到的收藏，和一批改动一个底子。一直只有一张：看了新的一回换成新的一批，没点过的都带着，页面不重来。
import { useEffect, useSyncExternalStore } from 'react';
import type { CheckSheet, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { createEditFeed, type EditFeed, type FeedShell } from './editFeed';
import { createPushed, type Pushed } from './pushed';

type SheetShell = Pick<WindowShell, 'check' | 'subscribe'>;

export interface CheckFeed extends EditFeed {
  /** 现在什么样；还没要到的是 null */
  readonly sheet: Pushed<CheckSheet | null>;
  /** 立即检查 */
  run(): Promise<void>;
}

const sheets = new WeakMap<WindowShell['check'], Pushed<CheckSheet | null>>(), feeds = new WeakMap<WindowShell['check'], CheckFeed>();

export function checkData({ check, subscribe }: SheetShell): Pushed<CheckSheet | null> {
  const data = sheets.get(check) ?? createPushed<CheckSheet | null>(subscribe, () => check.sheet(), null);
  sheets.set(check, data);
  return data;
}

/** on：用得着才去要 */
export function useCheck(shell: SheetShell, on = true): CheckSheet | null {
  const data = checkData(shell), sheet = useSyncExternalStore(data.subscribe, data.get);
  useEffect(() => void (on && data.start()), [data, on]);
  return sheet;
}

export function checkFeed(shell: FeedShell): CheckFeed {
  const feed = feeds.get(shell.check) ?? createCheckFeed(shell);
  feeds.set(shell.check, feed);
  return feed;
}

export function createCheckFeed(shell: FeedShell): CheckFeed {
  const sheet = checkData(shell);
  // 单子和它是哪一批一起要：先看现在是哪一批，再要那一批
  const feed = createEditFeed(shell, async () => {
    const reply = await sheet.again();
    return reply.ok ? { ok: true, value: reply.value!.batch } : reply;
  });
  return Object.assign(feed, {
    sheet,
    async run() {
      const reply = await shell.check.run();
      if (!reply.ok) return void showToast(`未能开始检查：${reply.reason === 'offline' ? '无法连接后台' : reply.message}`, { icon: 'alert' });
      feed.again();
    },
  });
}

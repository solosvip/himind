// 收件箱里 himind 自己去收的一条走到哪了（GitHub这条线第 05 张）：一颗状态小点、一句话，写在那行小字的最前面。
import type { WaitingFetch } from '../../bridge';
import { StatusDot, type DotState } from '../../parts';
import { nextTimeText } from '../../shared';

const DOT: Record<WaitingFetch['state'], DotState> = { queued: 'waiting', running: 'running', paused: 'waiting', failed: 'failed' };

/** 排着写「等待收取」，在收写「正在收取」，停着写为什么、几点自动继续，没收成写为什么 */
export function fetchText({ state, why, until }: Pick<WaitingFetch, 'state' | 'why' | 'until'>, now: Date): string {
  if (state === 'queued') return '等待收取';
  if (state === 'running') return '正在收取';
  return state === 'paused' && until ? `${why}，${nextTimeText(until, now)} 自动继续` : (why ?? '');
}

export function FetchNote({ fetch, now }: { fetch: WaitingFetch; now: Date }) {
  return (
    <span className="inbox-fetch" data-state={fetch.state}>
      <StatusDot state={DOT[fetch.state]} />
      <span className="inbox-fetch-text">{fetchText(fetch, now)}</span>
    </span>
  );
}

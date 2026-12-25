// 正在收进来、还没到墙上的 GitHub 项目（GitHub这条线第 12 张，照搬 HiGitHub 的 incoming）：窗口里贴的、手机发来的，名单就是收件箱那一份。
// 跟着星标没收成的不在这里（可能有一批早就删掉的项目），在收件箱里。
import { useLayoutEffect, useRef, useState } from 'react';
import type { WaitingFetch, WaitingLink } from '../../bridge';
import { parseAddress, type ProjectLink } from './link';

export interface Incoming {
  link: ProjectLink;
  fetch: WaitingFetch;
}

/** 名单里划掉了、墙上还没出来的，原处多留一会儿：不然底下的墙先缩上去再推下来 */
const HOLD_MS = 2000;

const keyOf = ({ url }: ProjectLink) => url.toLowerCase();

export function incomingOf(links: readonly WaitingLink[]): Incoming[] {
  return links.flatMap((one) => {
    const link = one.source === 'github' && one.from !== 'GitHub 星标' ? parseAddress(one.url)?.project : null;
    return link && one.fetch ? [{ link, fetch: one.fetch }] : [];
  });
}

/** 刚划掉的那几个：没收成的划掉是用户移走的，不留 */
export const justSaved = (before: readonly Incoming[], now: readonly Incoming[]) =>
  before.filter((one) => one.fetch.state !== 'failed' && !now.some((other) => keyOf(other.link) === keyOf(one.link)));

/** saved：墙上已经有了没有 */
export function useIncoming(links: readonly WaitingLink[], saved: (link: ProjectLink) => boolean): Incoming[] {
  const now = incomingOf(links);
  const before = useRef(now);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const [held, setHeld] = useState<readonly Incoming[]>([]);
  // 画出来之前就补上，不会闪一下空的
  useLayoutEffect(() => {
    const gone = justSaved(before.current, now);
    before.current = now;
    if (!gone.length) return;
    setHeld(gone);
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setHeld([]), HOLD_MS);
    // 只在名单换了一份时比
  }, [links]);
  useLayoutEffect(() => () => clearTimeout(timer.current), []);
  const listed = new Set(now.map((one) => keyOf(one.link)));
  return [...now, ...held.filter((one) => !listed.has(keyOf(one.link)))].filter((one) => !saved(one.link));
}

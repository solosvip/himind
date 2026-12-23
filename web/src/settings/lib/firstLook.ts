// 设置的一页头一次进来（待定第 76 张）：数据回来之前先不露出来，免得开关先画成关着再滑开、按钮先灰再黑、几行先没有再冒出来。
// 后台一两帧就回了，看不出等过；慢过 PATIENCE 就照没有的先露（各组自己写着「正在读取」）。再进来照上次读到的画（useRemote），不用等。
// 卡住的那段不算等：点进来紧接着网页卡住（主线程被占）时，钟在卡住的那段里就走完了，卡住一结束它比「数据回来、画上去」先到，
// 照没数据的先露，数据随后回来，开着的开关从关着滑过去（待定第 95 张顺带发现，2026-12-05 用户定要管）。钟晚到了一大截（超过 PATIENCE）
// 就是卡住过，那段时间用户看到的是不动的画面、没在看着空白等；从卡住结束起再等一个 PATIENCE。
import { useLayoutEffect, useRef, useState, type RefObject } from 'react';

/** 最多等多久（毫秒）再露出来 */
const PATIENCE = 150;

const loading = new Set<object>();
const waiting = new Set<() => void>();
const arrived = (one: object) => {
  if (loading.delete(one) && !loading.size) for (const tell of [...waiting]) tell();
};

/** 头一次在要、还没回来的时候 on 是 true（useRemote 用） */
export function useFirstLoad(on: boolean) {
  const me = useRef({}).current;
  // 在布局那一步说回来了：这时新的样子已经画上去了
  useLayoutEffect(() => {
    if (on) loading.add(me);
    else arrived(me);
  }, [on, me]);
  useLayoutEffect(() => () => arrived(me), [me]);
}

/** 这一页先别露：hidden 写在最外面那一块上。里面的几组先登记完（它们的布局那一步在前），都不用等的当场就露 */
export function useFirstLook(): { root: RefObject<HTMLDivElement | null>; hidden: boolean } {
  const root = useRef<HTMLDivElement>(null);
  const [hidden, setHidden] = useState(true);
  useLayoutEffect(() => {
    if (!loading.size) return setHidden(false);
    const show = () => {
      // 先让新的样子不带动画地画上去，再露出来
      root.current?.getBoundingClientRect();
      setHidden(false);
    };
    waiting.add(show);
    let due = performance.now() + PATIENCE;
    const ring = () => {
      const now = performance.now();
      if (now - due <= PATIENCE) return show();
      due = now + PATIENCE;
      timer = window.setTimeout(ring, PATIENCE);
    };
    let timer = window.setTimeout(ring, PATIENCE);
    return () => {
      waiting.delete(show);
      clearTimeout(timer);
    };
  }, []);
  return { root, hidden };
}

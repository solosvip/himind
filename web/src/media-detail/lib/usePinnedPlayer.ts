// 视频详情往下滚时播放区停在顶上（工具栏下面）不走，好边看文字稿边点着跳（照新原型 视频.js 的 pinPlayer、新原型 视频浮在顶上.js）：
// 滚多少缩多少，最矮缩到看得见的高度的一半；宽按视频的比例一起缩、居中，两边是纸，文字稿从它下面滚过。
// 下面垫一块和缩掉的一样高的空白，后面的字不跟着往上跳；还没滚时就是原来的样子（铺满这一栏、高按比例）。
// 竖屏视频铺满宽会比窗口还高：一打开时最高到看得见的高度减去给标题、作者留的一截（video-title-room），标题和作者一打开就看得到。
// 窗口、铺满、侧栏一变，这一栏的宽跟着变，跟着重算。
import { useLayoutEffect, type RefObject } from 'react';
import { tokenPx } from '../../parts';

export function usePinnedPlayer(stage: RefObject<HTMLElement | null>, pad: RefObject<HTMLElement | null>, ratio: number): void {
  useLayoutEffect(() => {
    const box = stage.current;
    const gap = pad.current;
    const sc = box?.closest<HTMLElement>('.scroller');
    const player = box?.firstElementChild;
    if (!box || !gap || !sc || !(player instanceof HTMLElement)) return;
    const size = () => {
      // 看得见的高度：滚动区去掉工具栏那一条；这一栏多宽量垫块（它和正文一样宽，停住那层左右多盖了一截，量它会偏宽）
      const vis = sc.clientHeight - (parseFloat(getComputedStyle(sc).paddingTop) || 0);
      const fill = gap.clientWidth / ratio;
      const rest = Math.min(fill, vis - tokenPx('--video-title-room'));
      const low = Math.min(rest, vis / 2);
      const now = Math.max(low, rest - sc.scrollTop);
      if (now > fill - 0.5) {
        player.style.removeProperty('--vd-w');
        player.style.removeProperty('--vd-h');
        gap.style.height = '';
        return;
      }
      player.style.setProperty('--vd-w', `${now * ratio}px`);
      player.style.setProperty('--vd-h', `${now}px`);
      gap.style.height = `${rest - now}px`;
    };
    size();
    sc.addEventListener('scroll', size, { passive: true });
    // 只看滚动区：这一栏的宽跟着它变；看垫块会自己改自己的高、一直重来
    const resized = new ResizeObserver(size);
    resized.observe(sc);
    return () => {
      sc.removeEventListener('scroll', size);
      resized.disconnect();
    };
  }, [stage, pad, ratio]);
}

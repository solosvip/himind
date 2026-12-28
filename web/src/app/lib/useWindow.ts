// 窗口本身的几样：多宽（拖窗口边时每一帧跟手）、在不在前台、后台在不在，和几栏分宽度要用的令牌。
import { useEffect, useState } from 'react';
import type { Shell } from '../../bridge';
import { tokenPx } from '../../parts';
import type { LayoutSizes } from './layout';

/** 拖窗口边缘停下来以后多久，各栏的宽度才又带动画 */
const RESIZE_SETTLE_MS = 200;

/** 窗口多宽；resizing：正在拖窗口边（这几帧宽度直接到位，不放动画） */
export function useWindowWidth() {
  const [size, setSize] = useState({ width: window.innerWidth, resizing: false });
  useEffect(() => {
    let frame = 0;
    let settle = 0;
    const resize = () => {
      if (frame) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        setSize({ width: window.innerWidth, resizing: true });
        clearTimeout(settle);
        settle = window.setTimeout(() => setSize((now) => ({ ...now, resizing: false })), RESIZE_SETTLE_MS);
      });
    };
    window.addEventListener('resize', resize);
    return () => {
      window.removeEventListener('resize', resize);
      cancelAnimationFrame(frame);
      clearTimeout(settle);
    };
  }, []);
  return size;
}

export const layoutSizes = (): LayoutSizes => ({
  winInset: tokenPx('--win-inset'),
  sidebarW: tokenPx('--sidebar-w'),
  panelGap: tokenPx('--panel-gap'),
  blockInset: tokenPx('--block-inset'),
  listSplitW: tokenPx('--list-split-w'),
  listMinW: tokenPx('--list-min-w'),
  detailMinW: tokenPx('--detail-min-w'),
  pageW: tokenPx('--detail-page-w'),
  pageListMinW: tokenPx('--list-page-min-w'),
  projectW: tokenPx('--detail-project-w'),
  settingsMinW: tokenPx('--settings-min-w'),
  // 和 shell.css 里侧栏收起时列表工具栏的 --tb-min-l 同一笔账（红绿灯让的 traffic-room，加「显示侧栏」和它后面的空），减去平时离白块边的 row-x
  bareRoom: tokenPx('--sp-12') + tokenPx('--traffic-w') + tokenPx('--sp-16') + tokenPx('--h-control') + tokenPx('--sp-8') - tokenPx('--row-x'),
});

/** 后台在不在；外框还没说时是 null（不先报「没开」） */
export function useAgentOnline(shell: Shell): boolean | null {
  const [online, setOnline] = useState<boolean | null>(null);
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'agent') setOnline(event.online);
      }),
    [shell],
  );
  return online;
}

/** 窗口在不在前台（外框说的）；还没说时当在前台，不先闪一下后台的样子 */
export function useWindowActive(shell: Shell): boolean {
  const [active, setActive] = useState(true);
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'active') setActive(event.active);
      }),
    [shell],
  );
  return active;
}

// 浮起来的东西画在这一层（挂在 body 上，盖在页面上面；视频全屏时挂在全屏的那一块里，外面的画不上去、也点不中）：开着的那个菜单或小面板，和正在淡出的。
// 每个页面的根上挂一次 <PartsLayer />（它里面有这一层和悬停说明、提示条、确认框那几层）。
import { useSyncExternalStore } from 'react';
import { createPortal } from 'react-dom';
import { useGoneFallback } from '../useGoneFallback';
import { closeFloat, floatStore, goneMenu, type OpenFloat } from './floatStore';
import { MenuView } from './Menu';
import { PanelView } from './Panel';

export function FloatLayer() {
  const { open, leaving } = useSyncExternalStore(floatStore.subscribe, floatStore.snapshot);
  // 开着的、淡出的放在同一串里：从开着变成淡出时还是同一个，下一级、位置都留着
  const all = open ? [...leaving, open] : leaving;
  return createPortal(
    all.map((menu) => <Floating key={menu.id} menu={menu} leaving={menu !== open} />),
    useSyncExternalStore(onFullscreen, () => document.fullscreenElement ?? document.body),
  );
}

// 进、退全屏时开着的先关（全屏时的 Esc 浏览器自己拿去退全屏了，页面收不到，不关菜单会留在原地）；
// 在这里关，不放在菜单里听：换地方画时菜单先被拿掉，轮不到它
function onFullscreen(changed: () => void) {
  const switched = () => {
    closeFloat({ instant: true });
    changed();
  };
  document.addEventListener('fullscreenchange', switched);
  return () => document.removeEventListener('fullscreenchange', switched);
}

function Floating({ menu, leaving }: { menu: OpenFloat; leaving: boolean }) {
  useGoneFallback(leaving, () => goneMenu(menu.id));
  return menu.kind === 'panel' ? <PanelView panel={menu} leaving={leaving} /> : <MenuView menu={menu} leaving={leaving} />;
}

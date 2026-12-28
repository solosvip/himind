// 开着菜单、小面板时在墙上点一下，只是收起它：不顺带点开底下那张图，也不把底下那条复制走、冲掉剪贴板里的东西。
import { useCallback, useEffect, useRef, type MouseEvent } from 'react';
import { layerOpen } from '../../parts';

/** 接在 onClickCapture 上 */
export function useDismiss(): (event: MouseEvent) => void {
  const dismissing = useRef(false);
  useEffect(() => {
    // 它们在 document 上听见按下就收了：赶在那以前看还开没开着
    const down = () => void (dismissing.current = layerOpen());
    window.addEventListener('pointerdown', down, true);
    return () => window.removeEventListener('pointerdown', down, true);
  }, []);
  return useCallback((event) => {
    // 键盘按出来的那一下（detail 是 0）前面没有按下，照常
    if (!dismissing.current || event.detail === 0) return;
    event.preventDefault();
    event.stopPropagation();
  }, []);
}

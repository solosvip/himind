// 关掉的菜单、提示条、确认框淡出画完（animationend）才从页面上拿掉；万一动画没跑（被系统关了、没画出来），过一会儿也拿掉。
import { useEffect } from 'react';

const FALLBACK_MS = 1000;

export function useGoneFallback(leaving: boolean, gone: () => void) {
  useEffect(() => {
    if (!leaving) return;
    const timer = window.setTimeout(gone, FALLBACK_MS);
    return () => window.clearTimeout(timer);
    // gone 每次画都是新的，只看 leaving 什么时候变
  }, [leaving]);
}

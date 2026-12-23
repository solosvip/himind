// 普通网页点开看哪一样：原版还是正文（网页这条线第 03 张）。工具栏上的切换（WebViewSwitch）和详情（WebDetail）在两处，共用这一份。
// 每次点开都先放原版，不记上次切到哪：详情每条重新画，画出来时重新登记，拿掉时清空。
import { useSyncExternalStore } from 'react';

export type WebView = 'page' | 'text';

let view: WebView | null = null;
const listeners = new Set<() => void>();

/** 现在开着的那一条能切换（原版、正文都有）时看的是哪一样；不能切换、没开着是 null */
export function setWebView(next: WebView | null): void {
  if (next === view) return;
  view = next;
  for (const listener of listeners) listener();
}

export function useWebView(): WebView | null {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => view,
  );
}

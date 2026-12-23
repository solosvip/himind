// 真外框的通道：himind 的窗口给网页装了 window.webkit.messageHandlers.himind，外框发来的调 window.__himind.receive
// （app/Sources/Shell/WebController.swift）。不在 himind 里就没有这个，返回 null。
import type { Transport } from './shell';

interface HimindWindow {
  webkit?: { messageHandlers?: { himind?: { postMessage(message: unknown): void } } };
  __himind?: { receive(message: unknown): void };
}

export function nativeTransport(): Transport | null {
  const page = window as unknown as HimindWindow;
  const handler = page.webkit?.messageHandlers?.himind;
  if (!handler) return null;
  return {
    post: (message) => handler.postMessage(message),
    listen: (receive) => {
      page.__himind = { receive };
    },
  };
}

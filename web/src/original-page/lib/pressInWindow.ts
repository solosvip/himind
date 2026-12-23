import type { PagePress } from './pageMessages';

/** 框里交回来的键：当成焦点在框上时在窗口里按的——从框这个元素发出，一路传到 document、window，窗口的快捷键、菜单、看大图照常认 */
export function pressInWindow(frame: HTMLIFrameElement, press: PagePress) {
  frame.dispatchEvent(new KeyboardEvent('keydown', { ...press, bubbles: true, cancelable: true }));
}

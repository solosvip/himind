// 按下就有反馈（DESIGN.md「三、颜色」）：行和卡片在按下的那一刻就是选中的灰，不等松手（和访达一样）。
// 按的是行里的按钮、链接、输入框时不算；右键、⌃ 点按是叫菜单，也不算。松手、拖走、窗口失去焦点，按下的样子收掉。
// 用 data-pressed 不用 :active——「按的不是里面的按钮」写成 :not(:has(button:active)) 浏览器不认。同一时间只有一处是按下的。
import type { PointerEvent } from 'react';

const CONTROLS = 'button, a[href], input, textarea, select, [role="button"], [role="switch"], [role="checkbox"]';

let pressed: HTMLElement | null = null;
let listening = false;

function release() {
  pressed?.removeAttribute('data-pressed');
  pressed = null;
}

function listen() {
  if (listening) return;
  listening = true;
  for (const type of ['pointerup', 'pointercancel', 'dragstart'] as const) document.addEventListener(type, release, true);
  window.addEventListener('blur', release);
}

/** 挂在行的 onPointerDown 上 */
export function pressOnDown(event: PointerEvent<HTMLElement>) {
  release();
  if (event.button !== 0 || event.ctrlKey) return;
  const row = event.currentTarget;
  const control = event.target instanceof Element ? event.target.closest(CONTROLS) : null;
  if (control && control !== row && row.contains(control)) return;
  listen();
  pressed = row;
  row.setAttribute('data-pressed', '');
}

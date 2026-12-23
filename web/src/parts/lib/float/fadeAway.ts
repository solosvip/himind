// 下一级菜单收起时也要淡出（出现、消失的东西必须动，DESIGN.md「动效」）：那一层在菜单里已经拿掉了，
// 这里照它原样复一份、摆在原来的位置淡出，画完就扔。复出来的只是个样子：不能点、读屏软件不念、没有编号（免得和真的那份撞号）。
const FALLBACK_MS = 1000;

export function fadeAway(el: HTMLElement) {
  const ghost = el.cloneNode(true) as HTMLElement;
  for (const node of [ghost, ...ghost.querySelectorAll('[id]')]) node.removeAttribute('id');
  ghost.removeAttribute('role');
  ghost.removeAttribute('aria-activedescendant');
  ghost.setAttribute('aria-hidden', 'true');
  ghost.tabIndex = -1;
  ghost.dataset.leaving = '';
  (el.parentElement ?? document.body).append(ghost);
  const remove = () => ghost.remove();
  ghost.addEventListener('animationend', (event) => event.target === ghost && remove());
  window.setTimeout(remove, FALLBACK_MS);
}

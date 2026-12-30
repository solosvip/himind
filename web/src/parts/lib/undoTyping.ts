// 焦点在输入框里时点了菜单栏的「撤销」：先问那个框自己。拆成一格一格的框（主题页改一段），回车断行、删行也要撤，浏览器自带的只认一格里打的字；
// 框自己不管的，照浏览器自带的撤。
export const UNDO_TYPING = 'undo-typing';

export function undoTyping(): void {
  const asked = new CustomEvent(UNDO_TYPING, { bubbles: true, cancelable: true });
  if (document.activeElement?.dispatchEvent(asked) ?? true) document.execCommand('undo');
}

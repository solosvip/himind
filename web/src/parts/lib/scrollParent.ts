// 离自己最近、能上下滚的那一层：长列表、卡片墙滚的外面那一栏，文字稿跟着放到哪滚的详情那一栏。
/** 离 el 最近、能上下滚的那一层 */
export function scrollParent(el: HTMLElement | null): HTMLElement | null {
  for (let up = el?.parentElement ?? null; up; up = up.parentElement) {
    const { overflowY } = getComputedStyle(up);
    if (overflowY === 'auto' || overflowY === 'scroll') return up;
  }
  return null;
}

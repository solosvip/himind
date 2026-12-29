// 看着一样东西在滚动区里露没露出来：停在顶上的那一条、工具栏里要不要写题目、翻到一半滚走了的那一行都靠它。
// 页面忙的时候浏览器把几回的消息攒成一次给，前面的已经过时：只认最后一条，不然会一直画着旧的样子，等到再滚一下才改过来。
export function watchSeen(onSeen: (now: IntersectionObserverEntry) => void, within: IntersectionObserverInit): IntersectionObserver {
  return new IntersectionObserver((told) => onSeen(told.at(-1)!), within);
}

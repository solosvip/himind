// 开着的面板（搜索面板、⌘K）：layerOpen 看有没有。一次只开一个（第 19 张工单）：开新的时，开着的那个先关上（叫它自己的 onClose），
// 两个面板不会叠在一起——⌘K 开着按 ⌘F 换成搜索面板，反过来也一样。
const open = new Set<() => void>();

/** 开了一个面板；回的是关上时叫的 */
export function paletteOpened(close: () => void): () => void {
  for (const other of [...open]) other();
  open.add(close);
  return () => {
    open.delete(close);
  };
}

export const paletteShown = () => open.size > 0;

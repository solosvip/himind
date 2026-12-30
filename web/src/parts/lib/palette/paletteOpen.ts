// 上方正中的面板（⌘K）开着没有：layerOpen 看它。
let open = 0;

/** 开了一个面板；回的是关上时叫的 */
export function paletteOpened(): () => void {
  open += 1;
  return () => void (open -= 1);
}

export const paletteShown = () => open > 0;

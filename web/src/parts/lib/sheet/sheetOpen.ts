// 开着的弹出窗口有几个：layerOpen 看有没有（开着时窗口那一级的快捷键、两指横划都不算）
let open = 0;

/** 开了一个；回的是关上时叫的 */
export function sheetOpened(): () => void {
  open += 1;
  let closed = false;
  return () => {
    if (closed) return;
    closed = true;
    open -= 1;
  };
}

export const sheetShown = () => open > 0;

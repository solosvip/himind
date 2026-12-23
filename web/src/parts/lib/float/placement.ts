// 浮起来的东西摆在哪（菜单、下一级、悬停说明）：只算数，不碰页面，好单独测。
// 规矩（docs/adr/0003、DESIGN.md「零件」）：贴着按钮下方展开，下面放不下翻到上面；右键菜单从鼠标那一点往右下展开，
// 放不下就往左、往上翻；下一级贴着这一项的右边，右边放不下翻到左边。不管怎么翻，都不出窗口（离窗口边至少 margin）。

export type Box = { left: number; top: number; width: number; height: number };
export type Size = { width: number; height: number };
export type Placed = { left: number; top: number; /** 从哪个角长出来（transform-origin） */ origin: string };

const clamp = (value: number, low: number, high: number) => Math.max(low, Math.min(value, high));

/** 贴着 anchor 下方（align 是左边对齐、右边对齐还是居中），下面放不下就放上面；左右、上下都夹在窗口里 */
export function placeBelow(anchor: Box, size: Size, view: Size, { align = 'start', gap, margin }: { align?: 'start' | 'end' | 'center'; gap: number; margin: number }): Placed {
  const x = align === 'end' ? anchor.left + anchor.width - size.width : align === 'center' ? anchor.left + anchor.width / 2 - size.width / 2 : anchor.left;
  const below = anchor.top + anchor.height + gap;
  const fitsBelow = below + size.height <= view.height - margin;
  const above = anchor.top - gap - size.height;
  const y = fitsBelow || above < margin ? below : above;
  const horizontal = align === 'end' ? 'right' : align === 'center' ? 'center' : 'left';
  return {
    left: clamp(x, margin, view.width - margin - size.width),
    top: clamp(y, margin, view.height - margin - size.height),
    origin: `${y === below ? 'top' : 'bottom'} ${horizontal}`,
  };
}

/** 贴着 anchor 上方（播放器的「⋯」：菜单浮在控制栏上面，不盖住它），上面放不下才放下面 */
export function placeAbove(anchor: Box, size: Size, view: Size, options: { align?: 'start' | 'end' | 'center'; gap: number; margin: number }): Placed {
  const y = anchor.top - options.gap - size.height;
  const below = placeBelow(anchor, size, view, options);
  if (y < options.margin) return below;
  return { ...below, top: y, origin: below.origin.replace('top', 'bottom') };
}

/** 右键菜单：从鼠标那一点往右下展开；右边放不下就往左展开，下面放不下就往上 */
export function placeAtPoint(point: { x: number; y: number }, size: Size, view: Size, { margin }: { margin: number }): Placed {
  const flipX = point.x + size.width > view.width - margin;
  const flipY = point.y + size.height > view.height - margin;
  const x = flipX ? point.x - size.width : point.x;
  const y = flipY ? point.y - size.height : point.y;
  return {
    left: clamp(x, margin, view.width - margin - size.width),
    top: clamp(y, margin, view.height - margin - size.height),
    origin: `${flipY ? 'bottom' : 'top'} ${flipX ? 'right' : 'left'}`,
  };
}

/** 下一级：贴着上一级的右边、叠 overlap（像 Mac 的菜单），第一项和这一项对齐（减去菜单的上内边距）；
 *  右边放不下就翻到左边；上下不出窗口 */
export function placeSubmenu(parent: Box, itemTop: number, size: Size, view: Size, { overlap, paddingTop, margin, floor }: { overlap: number; paddingTop: number; margin: number; /** 底边不低过这里 */ floor?: number }): Placed & { flipped: boolean } {
  const right = parent.left + parent.width - overlap;
  const flipped = right + size.width > view.width - margin;
  const x = flipped ? parent.left - size.width + overlap : right;
  return {
    left: clamp(x, margin, view.width - margin - size.width),
    top: clamp(Math.min(itemTop - paddingTop, (floor ?? Infinity) - size.height), margin, view.height - margin - size.height),
    origin: flipped ? 'top right' : 'top left',
    flipped,
  };
}

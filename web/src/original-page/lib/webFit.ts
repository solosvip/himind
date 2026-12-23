// 普通网页的原版在框里怎么摆的两条算法（webPage.ts 用），单独放着好测。

/** 差这么几个像素的不算宽出去：小数、阴影撑出来的 */
const SLACK = 8;
/** 最多照框的几倍宽排：再宽多半是藏在右边的菜单、一长条轮播，照它缩字就看不清了 */
const WIDEST = 2.5;

/** 内容要多宽才放得下；现在就放得下是 0。整个在框右边外面的（藏着的菜单）不算 */
export function frameNeeds(boxes: readonly { left: number; right: number }[], width: number): number {
  const reach = boxes.filter((box) => box.left < width).reduce((most, box) => Math.max(most, box.right), 0);
  return reach > width + SLACK ? Math.min(Math.ceil(reach), Math.floor(width * WIDEST)) : 0;
}

/** 请外面排多宽：排宽了还是差那么多的，是它自己总要伸出去一截（跟着框宽走），再宽也放不下，收回来不再要。
 *  还没排宽就又量了一回的（详情正在变窄，退出铺满、拖分隔线）不算，接着要 */
export function widthAsker(): (need: number, width: number) => number {
  let asked = 0;
  let short = 0;
  let from = 0;
  let given = false;
  return (need, width) => {
    if (given) return 0;
    if (need === 0) return asked;
    if (asked && width > from && need - width >= short - 2) {
      given = true;
      return 0;
    }
    short = need - width;
    from = width;
    asked = need;
    return asked;
  };
}

export interface Floating {
  top: number;
  bottom: number;
  width: number;
  height: number;
  /** 一屏多高、框多宽 */
  screen: number;
  across: number;
  /** 盖在正文上面（z-index 大于 0）；垫在底下的背景不是 */
  above: boolean;
  /** 它里面的字占整页的几成 */
  share: number;
}

/** 钉在屏幕上的一样东西放哪：pinned 照第一屏定住；end 挪到整页最后（横贯屏幕的底栏，定在第一屏会一直盖着一段正文）；
 *  gone 收掉（盖住整屏的弹窗、遮罩；字占了大半的是网页自己的内容，不收）；hidden 本来就在屏幕外面藏着，框高了会露出来，接着藏 */
export function floatingPlace(one: Floating): 'pinned' | 'end' | 'gone' | 'hidden' {
  if (one.width === 0 || one.height === 0) return 'pinned';
  if (one.top >= one.screen || one.bottom <= 0) return 'hidden';
  const wide = one.width >= one.across / 2;
  if (wide && one.above && one.height >= one.screen * 0.6) return one.share < 0.3 ? 'gone' : 'pinned';
  return wide && one.top >= one.screen / 2 && one.bottom >= one.screen * 0.9 ? 'end' : 'pinned';
}

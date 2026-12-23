// 一条推文的图怎么排（界面整理第 02 张，DESIGN.md「十、布局」推文配图）：都在字下面、占满那一栏，左右不留空。只算比例，不碰页面：
// 一张：铺满，比方形还高的裁到方；几张：一样高、排成齐边的一排正好占满；排下来太矮的（横图几张、五张以上）改成左右滑。
// 全用「占这一栏宽的几成」说，窗口宽窄、引用卡片里都照样；列表估高（item-list 的 rowHeight）也照它，画的和估的一样高。
type Size = { width: number; height: number };

export type Wall =
  | { kind: 'one'; ratio: number }
  /** shares：各占几份宽 */
  | { kind: 'row'; ratio: number; shares: number[] }
  /** widths：各占这一栏宽的几成（加起来超过 1，超出的滑着看） */
  | { kind: 'slide'; ratio: number; widths: number[] };

/** 不知道尺寸的照这个占位 */
const UNKNOWN = 16 / 9;
/** 单张最竖裁到方 */
const SQUARE = 1;
/** 一排里的一张：最竖到手机截图、最横到这样，再过分的各裁一点 */
const IN_ROW = [0.46, 2.2] as const;
/** 一排的宽高比超过它（整排不到这一栏宽的一半高）就看不清了，改成左右滑 */
const FLAT = 2.08;
/** 滑着看的一张：最竖、最横 */
const IN_SLIDE = [0.6, 1.9] as const;
/** 第一张最宽占这一栏的几成：右边总露出下一张的一截，看得出能滑 */
const FIRST = 0.88;
/** 滑着看的最高到这一栏宽的几成 */
const TALLEST = 0.82;

const ratioOf = ({ width, height }: Size) => (width > 0 && height > 0 ? width / height : UNKNOWN);
const within = (value: number, [low, high]: readonly [number, number]) => Math.min(high, Math.max(low, value));

/** 这几张怎么排；ratio 是整块的宽 ÷ 高。没有图是 null */
export function wallOf(media: readonly Size[]): Wall | null {
  const [first] = media;
  if (!first) return null;
  if (media.length === 1) return { kind: 'one', ratio: Math.max(SQUARE, ratioOf(first)) };
  const shares = media.map((one) => within(ratioOf(one), IN_ROW));
  const sum = shares.reduce((a, b) => a + b, 0);
  // 两张手机截图并排比这一栏还高：整排收到方，各裁掉一点
  if (sum <= FLAT) return { kind: 'row', ratio: Math.max(SQUARE, sum), shares };
  const ratios = media.map((one) => within(ratioOf(one), IN_SLIDE));
  const height = Math.min(TALLEST, FIRST / ratios[0]!);
  return { kind: 'slide', ratio: 1 / height, widths: ratios.map((ratio) => ratio * height) };
}

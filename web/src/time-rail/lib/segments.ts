// 时间轴的一段段怎么分、每一根摆在哪（DESIGN.md「十二」长列表、时间轴；照新原型 推特.js 的 scrubber）：
// - 最近 30 天（按日历日，含今天）每天一段，更早的每月一段；空的段不画。条数由后台按分界数（counts），不把整张列表读出来。
// - 一屏放不下（间距小于最小值）时，从最早的一年起把整年的月并成一段，并到放得下为止。
// - 等间距排，天和月之间空一格；第一根和最后一根之外各多出 pad（鼠标从上下滑进来也接得住）。
// 「现在」由调用方传进来，检查里好固定。列表照存的时间从新到旧排，后台数的也是存的时间，一段是 [from, to)。

export type SegmentKind = 'day' | 'month' | 'year';

export interface Segment {
  kind: SegmentKind;
  /** 这一段从什么时候起（含） */
  from: Date;
  /** 到什么时候为止（不含） */
  to: Date;
  count: number;
  /** 这一段最新那条在整张列表里排第几（从 0 数） */
  first: number;
}

export interface RailSizes {
  /** 间距最大多少 */
  step: number;
  /** 间距最小多少；再小就并成年 */
  min: number;
  /** 第一根之上、最后一根之下多出的可点范围 */
  pad: number;
}

const DAYS = 30;

const dayOf = (at: Date, plus = 0) => new Date(at.getFullYear(), at.getMonth(), at.getDate() + plus);
const monthOf = (at: Date, plus = 0) => new Date(at.getFullYear(), at.getMonth() + plus, 1);
/** 每天一段从哪天起：今天往前数，一共 30 天 */
const daysFrom = (now: Date) => dayOf(now, 1 - DAYS);

/** 问后台条数用的分界，从早到晚：最早那条的月初起每月一个，最近 30 天每天一个，最后一个比最新那条和「现在」都晚 */
export function railEdges(oldest: Date, newest: Date, now: Date): Date[] {
  const days = daysFrom(now);
  const edges: Date[] = [];
  for (let month = monthOf(oldest); month < days; month = monthOf(month, 1)) edges.push(month);
  const latest = Math.max(now.getTime(), newest.getTime());
  for (let day = days; ; day = dayOf(day, 1)) {
    edges.push(day);
    if (day.getTime() > latest) break;
  }
  return edges;
}

/** 后台数回来的条数（从早到晚，比分界少一个）排成一段段，新的在前；对不上就一段都不要 */
export function segmentsFrom(edges: readonly Date[], counts: readonly number[], now: Date): Segment[] {
  if (counts.length !== edges.length - 1) return [];
  const days = daysFrom(now);
  const segments: Segment[] = [];
  let first = 0;
  for (let i = counts.length - 1; i >= 0; i--) {
    const [from, to, count] = [edges[i]!, edges[i + 1]!, counts[i]!];
    if (count > 0) segments.push({ kind: from >= days ? 'day' : 'month', from, to, count, first });
    first += count;
  }
  return segments;
}

/** 某一刻落在哪一段（新的在前的下标）；比最新的还新算第一段，比最早的还早、或落在空着没画的那几段里，算更早的那一段 */
export function segmentAt(segments: readonly Segment[], at: Date): number {
  const found = segments.findIndex((one) => one.from <= at);
  return found < 0 ? segments.length - 1 : found;
}

/** 一共要几个间距：根与根之间各一个，有天也有更早的时再空一格 */
function spacings(segments: readonly Segment[]): number {
  if (segments.length === 0) return 0;
  const days = segments.some((one) => one.kind === 'day');
  const older = segments.some((one) => one.kind !== 'day');
  return segments.length - 1 + (days && older ? 1 : 0);
}

/** 放进 height 高的地方：间距小于最小值时，从最早的一年起把整年的月并成一段 */
export function mergeYears(segments: readonly Segment[], height: number, sizes: RailSizes): Segment[] {
  const room = height - 2 * sizes.pad;
  let out = [...segments];
  while (spacings(out) * sizes.min > room) {
    const months = out.filter((one) => one.kind === 'month');
    const oldest = months.at(-1);
    if (!oldest) break;
    const year = oldest.from.getFullYear();
    const group = months.filter((one) => one.from.getFullYear() === year);
    const newest = group[0]!;
    const merged: Segment = {
      kind: 'year',
      from: oldest.from,
      to: newest.to,
      count: group.reduce((sum, one) => sum + one.count, 0),
      first: newest.first,
    };
    const at = out.indexOf(newest);
    out = out.filter((one) => !group.includes(one));
    out.splice(at, 0, merged);
  }
  return out;
}

/** 每一根离轴顶多远、间距、整条多高（放进 height 高的地方，间距在最小、最大之间） */
export function layoutRail(segments: readonly Segment[], height: number, sizes: RailSizes): { ys: number[]; step: number; height: number } {
  const count = spacings(segments);
  const fit = count ? (height - 2 * sizes.pad) / count : sizes.step;
  const step = Math.max(sizes.min, Math.min(sizes.step, fit));
  const ys: number[] = [];
  let y = sizes.pad;
  segments.forEach((one, k) => {
    if (k > 0 && one.kind !== 'day' && segments[k - 1]!.kind === 'day') y += step;
    ys.push(y);
    y += step;
  });
  return { ys, step, height: (ys.at(-1) ?? 0) + sizes.pad };
}

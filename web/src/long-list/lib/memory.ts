// 每个列表看到哪（DESIGN.md「交互」：每个列表记住看到哪一条——最上面露出来的那条、离顶多远——怎么回来都回到那里）。
// 整扇窗口一份，按列表的名字（place）记；列表每次滚完、画完记一笔，换页回来照它摆回。
import type { RowKey } from './heights';

/** 眼前那一行：哪一行、它的上沿离滚动区的上沿多远；'top' 是停在整张列表的最顶上（新来的出现在最上面） */
export type Spot = { key: RowKey; offset: number } | 'top';

const spots = new Map<string, Spot>();

export const recall = (place: string): Spot | null => spots.get(place) ?? null;

export function remember(place: string, spot: Spot): void {
  spots.set(place, spot);
}

/** 下回从头看（换了筛选等于换了一张列表，从头看）：记成停在最顶上，列表装上时钉到顶。
 *  不能只是不记：换筛选时旧的那份留到新的到（app 的 useSteadyList），滚动区没空过，不钉就停在旧的那份滚到的地方（待定第 152 张） */
export function forget(place: string): void {
  spots.set(place, 'top');
}

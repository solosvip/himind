// 分类的上下两层（快速决策和技能第 09 张，用户 12-13 选「侧栏里一棵树，全部摊开」）：最多再分一层，子分类在名单里紧跟在上一层后面（后台排好的）。
// 放进子分类的只记在子分类里；看上一层、数上一层有几条时连子分类里的一起算。这里只有纯逻辑。
import { categorySet, type Category } from '../../bridge';

/** 写给人看的一个分类：path 连着上一层（「生图提示词 › 人像」），最上层的就是它的名字 */
export interface ShownCategory extends Category {
  path: string;
}

/** 这个来源的收藏能放进哪些：它用的那一套（图片、GitHub 各有自己的，别的共用一套），照原来的先后 */
export function categoriesFor(source: string, list: readonly Category[]): Category[] {
  const set = categorySet(source);
  return list.filter((one) => (one.source ?? null) === set);
}

/** 一个分类连着上一层怎么写 */
export function categoryPath(category: Category, list: readonly Category[]): string {
  const above = category.parent === null ? undefined : list.find((one) => one.id === category.parent);
  return above ? `${above.name} › ${category.name}` : category.name;
}

/** 一条在哪几个分类里，写给人看（照侧栏的顺序）：已经在子分类里的，不再单写它的上一层 */
export function shownCategories(ids: readonly number[], list: readonly Category[]): ShownCategory[] {
  const inside = list.filter((one) => ids.includes(one.id));
  return inside.filter((one) => !inside.some((child) => child.parent === one.id)).map((one) => ({ ...one, path: categoryPath(one, list) }));
}

/** 一个分类的子分类的编号 */
export const childIds = (id: number, list: readonly Category[]): number[] => list.filter((one) => one.parent === id).map((one) => one.id);

/** 这个分类连它的子分类：看它、数它都算这几个里的 */
export const withChildren = (id: number, list: readonly Category[]): number[] => [id, ...childIds(id, list)];

/** 一层层摆：最上层的一个一块，带着它的子分类 */
export function branches(list: readonly Category[]): { category: Category; children: Category[] }[] {
  return list.filter((one) => one.parent === null).map((category) => ({ category, children: list.filter((one) => one.parent === category.id) }));
}

/** 把 id 挪到同一层的第 to 个，上一层带着子分类一起走；回整份名单的新顺序 */
export function reordered(list: readonly Category[], id: number, to: number): Category[] {
  const moved = list.find((one) => one.id === id);
  if (!moved) return [...list];
  const level = list.filter((one) => one.parent === moved.parent && one.id !== id);
  level.splice(to, 0, moved);
  const tops = moved.parent === null ? level : list.filter((one) => one.parent === null);
  const subs = list.filter((one) => one.parent !== null);
  const children = moved.parent === null ? subs : [...subs.filter((one) => one.parent !== moved.parent), ...level];
  return tops.flatMap((top) => [top, ...children.filter((one) => one.parent === top.id)]);
}

/** 能挪到哪几个下面：最上层的，不含它自己和现在的上一层；它自己有子分类的哪儿都不能去（最多两层） */
export function homesFor(category: Category, list: readonly Category[]): Category[] {
  if (childIds(category.id, list).length > 0) return [];
  return list.filter((one) => one.parent === null && one.id !== category.id && one.id !== category.parent);
}

/** 刚建好的放进名单：子分类排在自己那一层的最后，不是整个名单的最后。
    名单里已经有它就不动：后台说「名单变了」可能比新建的回话先到，要来的那一份里已经有了，再加一次侧栏会出现两个（待定第 140 张） */
export function added(now: readonly Category[], made: Category): readonly Category[] {
  if (now.some((one) => one.id === made.id)) return now;
  const last = made.parent === null ? -1 : now.findLastIndex((one) => one.id === made.parent || one.parent === made.parent);
  return last < 0 ? [...now, made] : now.toSpliced(last + 1, 0, made);
}

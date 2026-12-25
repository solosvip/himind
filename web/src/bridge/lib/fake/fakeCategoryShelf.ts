// 假外框里停用的分类（GitHub这条线第 17 张，照后台 app/Sources/Agent/Library/ItemCategories+Shelf.swift 回）：停用＝连子分类一起从名单里拿下来，里面的搬到选的分类；
// 启用放回原来的位置、里面是空的。别的几条照旧给 fakeCategories 回。撤销照前后两份比出来（fakeUndo），撤了的编号又在名单里，就不算停用着。
import { SHELF_PATH, SHELVE_PATH, REMOVE_PATH, type Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';
import { answerCategories, treeOrder, type CategoryAnswer } from './fakeCategories';

interface Shelved {
  id: number;
  at: string;
  category: Category;
  children: Category[];
  /** 原来排第几个 */
  rank: number;
}

const fail = (status: number, error: string): CategoryAnswer => ({ status, body: { error } });
const MISSING = '此分类不存在，可能已被删除';

export function fakeCategoryShelf() {
  let all: Shelved[] = [];

  function shelve(items: readonly WireItem[], categories: readonly Category[], { id, to }: { id?: number; to?: number }): CategoryAnswer {
    const category = categories.find((one) => one.id === id), target = categories.find((one) => one.id === to);
    if (!category || (to !== undefined && (!target || target.id === id || target.parent === id))) return fail(404, MISSING);
    if (target && target.source !== category.source) return fail(409, '图片和 GitHub 有单独的分类，不能放进其他来源的分类');
    const gone = answerCategories(items, categories, 'POST', REMOVE_PATH, JSON.stringify({ id, children: true }))!;
    const moved = gone.items!.map((item) =>
      target && gone.changed!.includes(item.id) ? { ...item, categories: [...new Set([...(item.categories ?? []), target.id])] } : item,
    );
    const shelved = { category, children: categories.filter((one) => one.parent === id), rank: categories.indexOf(category) };
    all = [{ id: Math.max(0, ...all.map((one) => one.id)) + 1, at: new Date().toISOString(), ...shelved }, ...all];
    return { ...gone, items: moved };
  }

  function start(categories: readonly Category[], id: number | undefined): CategoryAnswer {
    const one = shelf(categories).find((each) => each.id === id);
    if (!one) return fail(404, MISSING);
    const { category, children, rank } = one;
    if (categories.some((each) => each.name === category.name && each.parent === category.parent && each.source === category.source)) {
      return fail(409, `已有名为「${category.name}」的分类`);
    }
    all = all.filter((each) => each !== one);
    return { status: 200, body: category, categories: treeOrder([...categories.slice(0, rank), category, ...children, ...categories.slice(rank)]) };
  }

  /** 撤销了的又在名单里 */
  const shelf = (categories: readonly Category[]) => all.filter((one) => !categories.some((each) => each.id === one.category.id));

  function answer(items: readonly WireItem[], categories: readonly Category[], method: string, path: string, body: string | undefined): CategoryAnswer | null {
    if (path === SHELF_PATH && method === 'GET') {
      const shelved = shelf(categories).map(({ id, at, category: { name, icon, note, source }, children }) =>
        ({ id, name, ...(icon ? { icon } : {}), ...(note ? { note } : {}), ...(source ? { source } : {}), children: children.map((one) => one.name), at }));
      return { status: 200, body: { shelved } };
    }
    if (path !== SHELF_PATH && path !== SHELVE_PATH) return answerCategories(items, categories, method, path, body);
    const fields = JSON.parse(body ?? '{}') as { id?: number; to?: number };
    return path === SHELVE_PATH ? shelve(items, categories, fields) : start(categories, fields.id);
  }

  return { answer };
}

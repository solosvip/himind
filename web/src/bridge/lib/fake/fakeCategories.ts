// 假外框照后台的样子回分类那几条路（app/Sources/Agent/Window/CategoryRoutes.swift、Library/ItemCategories.swift，第 13 张工单）：
// 列出、新建、改名、换图标、删掉、排顺序，几条放进、移出。规矩和后台一样：名字去掉头尾空白、不能空、不能重、最多 40 个字；
// 能再分一层（快速决策和技能第 09 张）：子分类总收在上一层后面，数上一层、看上一层时连子分类里的一起算。
// 图片、GitHub 各有自己的一套（图片页第 02 张）：不重名、排顺序、挪动只在自己那一套里，一条只能放进它的来源用的那一套。
// 一条在哪几个分类里照侧栏的顺序写；放进、移出、删掉以后回话，再说这几条变了。
import { CATEGORIES_PATH, categorySet, FILE_PATH, ICON_PATH, MAX_NAME, MAX_NOTE, MOVE_PATH, NOTE_PATH } from '../categoryProtocol';
import { ORDER_PATH, REMOVE_PATH, RENAME_PATH, type Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

export interface CategoryAnswer extends FakeReply {
  /** 改过以后的整张表、全部分类（只有改成了才有） */
  items?: WireItem[];
  categories?: Category[];
  /** 要说变了的那几条 */
  changed?: number[];
}

const PATHS = [CATEGORIES_PATH, RENAME_PATH, ICON_PATH, NOTE_PATH, REMOVE_PATH, ORDER_PATH, MOVE_PATH, FILE_PATH];

// 拼音首字母：后台照系统的转写算（NameSpelling），假外框只认新原型分类名和检查里新建的那几个字，别的英文、数字取每个词的头一个字母
const HAN: Record<string, string> = { 生: 's', 图: 't', 提: 't', 示: 's', 词: 'c', 一: 'y', 人: 'r', 公: 'g', 司: 's', 工: 'g', 具: 'j', 写: 'x', 作: 'z', 方: 'f', 法: 'f', 新: 'x', 分: 'f', 类: 'l' };
export const fakeInitials = (name: string) =>
  (name.toLowerCase().match(/[a-z0-9]+|[\u4e00-\u9fff]/g) ?? []).map((word) => HAN[word] ?? (/^[a-z0-9]/.test(word) ? word[0] : '')).join('');
const makeCategory = (id: number, name: string, icon: string | null = null, parent: number | null = null, source: string | null = null): Category =>
  ({ id, name, initials: fakeInitials(name), icon, parent, ...(source ? { source } : {}) });

/** 有图片了，图片那一套先有的几个（后台 CoreDatabase.startImageCategories）：接在已有的后面 */
export const withImageCategories = (list: readonly Category[]): Category[] => {
  const top = Math.max(0, ...list.map((one) => one.id));
  return [...list, ...['界面', '海报', '插画', '照片', '图表', '字体'].map((name, n) => makeCategory(top + n + 1, name, null, null, 'image'))];
};

/** 子分类收到各自的上一层后面，别的照给的先后 */
export const treeOrder = (list: readonly Category[]): Category[] =>
  list.filter((one) => one.parent === null).flatMap((top) => [top, ...list.filter((one) => one.parent === top.id)]);

/** 一条算在哪几个分类里：在子分类里的，上一层也算 */
export function countedIn(ids: readonly number[] = [], categories: readonly Category[]): number[] {
  const above = categories.filter((one) => one.parent !== null && ids.includes(one.id)).map((one) => one.parent!);
  return [...new Set([...ids, ...above])];
}
const OTHER_SET = '图片和 GitHub 有单独的分类，不能放进其他来源的分类';
const fail = (status: number, error: string): CategoryAnswer => ({ status, body: { error } });

/** 这条路假外框认不认；认就回话 */
export function answerCategories(items: readonly WireItem[], categories: readonly Category[], method: string, path: string, body: string | undefined): CategoryAnswer | null {
  if (!PATHS.includes(path)) return null;
  if (path === CATEGORIES_PATH && method === 'GET') return { status: 200, body: { categories } };
  if (method !== 'POST') return fail(405, `${path} 不收 ${method}`);
  let fields: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(body ?? '');
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) return fail(400, '正文不是合法的 JSON');
    fields = parsed as Record<string, unknown>;
  } catch {
    return fail(400, '正文不是合法的 JSON');
  }
  const exists = (id: unknown) => categories.some((one) => one.id === id);
  // 一条在哪几个分类里照这个顺序写
  const sorted = (ids: number[], order: readonly Category[]) => order.map((one) => one.id).filter((id) => ids.includes(id));
  // 分类换了先后：每条的分类也照新的先后写
  const reordered = (order: Category[]): CategoryAnswer => {
    const next = items.map((item) => ({ ...item, categories: sorted(item.categories ?? [], order) }));
    return { status: 200, body: { categories: order }, categories: order, items: next };
  };
  // 和后台一样：同一层里不重名，不同的上一层下面可以同名（待定第 150 张）；撞了说清在哪一层
  const taken = (name: string, parent: number | null, except: number | null, source: string | null): CategoryAnswer | null => {
    if (!categories.some((one) => one.name === name && one.parent === parent && one.id !== except && (one.source ?? null) === source)) return null;
    const above = categories.find((one) => one.id === parent);
    return fail(409, above ? `「${above.name}」下已有名为「${name}」的分类` : `已有名为「${name}」的分类`);
  };
  const named = (parent: number | null, except: number | null, source: string | null): string | CategoryAnswer => {
    if (typeof fields.name !== 'string') return fail(400, 'name 要分类名称');
    const name = fields.name.trim();
    if (!name) return fail(400, '分类名称不能为空');
    if ([...name].length > MAX_NAME) return fail(400, `分类名称最多 ${MAX_NAME} 个字`);
    return taken(name, parent, except, source) ?? name;
  };

  if (path === CATEGORIES_PATH) {
    const parent = (fields.parent as number | undefined) ?? null;
    if (parent !== null && !exists(parent)) return fail(404, '此分类不存在，可能已被删除');
    if (parent !== null && categories.find((one) => one.id === parent)!.parent !== null) return fail(409, '分类最多分两层');
    const above = categories.find((one) => one.id === parent);
    const source = above ? (above.source ?? null) : categorySet(String(fields.source));
    const name = named(parent, null, source);
    if (typeof name !== 'string') return name;
    const made = makeCategory(Math.max(0, ...categories.map((one) => one.id)) + 1, name, null, parent, source);
    return { status: 200, body: made, categories: treeOrder([...categories, made]) };
  }
  if (path === RENAME_PATH) {
    const old = categories.find((one) => one.id === fields.id);
    if (!old) return fail(404, '此分类不存在，可能已被删除');
    const name = named(old.parent, old.id, old.source ?? null);
    if (typeof name !== 'string') return name;
    const renamed = { ...old, ...makeCategory(old.id, name, old.icon, old.parent) };
    return { status: 200, body: renamed, categories: categories.map((one) => (one.id === renamed.id ? renamed : one)) };
  }
  if (path === ICON_PATH) {
    // 和后台一样：图标名是英文字母、数字，null 改回自动配；不写 icon 不收
    if (fields.icon !== null && !(typeof fields.icon === 'string' && /^[A-Za-z0-9]{1,40}$/.test(fields.icon))) return fail(400, 'icon 要图标名');
    const old = categories.find((one) => one.id === fields.id);
    if (!old) return fail(404, '此分类不存在，可能已被删除');
    const changed = { ...old, icon: fields.icon as string | null };
    return { status: 200, body: changed, categories: categories.map((one) => (one.id === changed.id ? changed : one)) };
  }
  if (path === NOTE_PATH) {
    // 和后台一样：头尾的空白去掉，空的、null 是删掉说明
    if (fields.note !== null && typeof fields.note !== 'string') return fail(400, 'note 要说明的文字，或 null 删掉说明');
    const note = (fields.note ?? '').trim();
    if (note.length > MAX_NOTE) return fail(400, `分类说明最多 ${MAX_NOTE} 个字`);
    const old = categories.find((one) => one.id === fields.id);
    if (!old) return fail(404, '此分类不存在，可能已被删除');
    const { note: _, ...rest } = old;
    const changed: Category = note ? { ...rest, note } : rest;
    return { status: 200, body: changed, categories: categories.map((one) => (one.id === changed.id ? changed : one)) };
  }
  if (path === REMOVE_PATH) {
    if (!exists(fields.id)) return fail(404, '此分类不存在，可能已被删除');
    const mine = categories.find((one) => one.id === fields.id)!.source;
    const tops = categories.filter((one) => one.parent === null && one.id !== fields.id && one.source === mine).map((one) => one.name);
    const clash = fields.children === true ? undefined : categories.find((one) => one.parent === fields.id && tops.includes(one.name));
    if (clash) return fail(409, `删除后「${clash.name}」会移到最上层，与已有的「${clash.name}」重名。请先改名，或选择连同子分类一起删除`);
    const doomed = categories.filter((one) => one.id === fields.id || (fields.children === true && one.parent === fields.id)).map((one) => one.id);
    const had = items.filter((item) => item.categories?.some((id) => doomed.includes(id))).map((item) => item.id);
    return {
      status: 200,
      body: { items: had },
      // 没一起删的子分类升到最上层，留在原来的位置
      categories: categories.filter((one) => !doomed.includes(one.id)).map((one) => (one.parent === fields.id ? { ...one, parent: null } : one)),
      items: items.map((item) => (had.includes(item.id) ? { ...item, categories: (item.categories ?? []).filter((id) => !doomed.includes(id)) } : item)),
      changed: had,
    };
  }
  if (path === ORDER_PATH) {
    const ids = fields.ids;
    if (!Array.isArray(ids) || ids.length === 0) return fail(400, 'ids 要全部分类的编号，照新的顺序');
    const own = categories.filter((one) => one.source === categories.find((first) => first.id === ids[0])?.source);
    const known = ids.every((id) => own.some((one) => one.id === id));
    if (ids.length !== own.length || new Set(ids).size !== ids.length || !known) return fail(409, '分类已有变动，请重新排序');
    const next = ids.map((id) => own.find((one) => one.id === id)!).values();
    return reordered(treeOrder(categories.map((one) => (own.includes(one) ? next.next().value! : one))));
  }
  if (path === MOVE_PATH) {
    const { id } = fields;
    const parent = fields.parent as number | null;
    const one = categories.find((each) => each.id === id);
    if (!one || (parent !== null && !exists(parent))) return fail(404, '此分类不存在，可能已被删除');
    const tooDeep = (each: Category) => each.parent === id || (each.id === parent && each.parent !== null);
    if (parent !== null && (parent === id || categories.some(tooDeep))) return fail(409, '分类最多分两层');
    if (parent !== null && categories.find((each) => each.id === parent)!.source !== one.source) return fail(409, OTHER_SET);
    const clash = taken(one.name, parent, one.id, one.source ?? null);
    if (clash) return clash;
    const rest = categories.filter((each) => each.id !== id);
    const after = parent === null ? rest.findLastIndex((each) => each.id === one.parent || each.parent === one.parent) + 1 : rest.length;
    const order = treeOrder([...rest.slice(0, after), { ...one, parent }, ...rest.slice(after)]);
    return reordered(order);
  }
  // 放进、移出
  const { ids, category, add } = fields;
  if (!Array.isArray(ids) || ids.length === 0 || !ids.every((id) => Number.isInteger(id) && id > 0)) return fail(400, 'ids 要 1～3000 个收藏的编号');
  if (typeof add !== 'boolean') return fail(400, 'add 要写 true（放进去）或 false（移出来）');
  if (!exists(category)) return fail(404, '此分类不存在，可能已被删除');
  const asked = [...new Set(ids as number[])];
  const set = categories.find((one) => one.id === category)!.source ?? null;
  if (add && items.some((item) => asked.includes(item.id) && categorySet(item.source) !== set)) return fail(409, OTHER_SET);
  const differs = (item: WireItem) => (item.categories ?? []).includes(category as number) !== add;
  const changed = asked.filter((id) => items.some((item) => item.id === id && differs(item)));
  // 自己动过的就不再算 AI 放的（后台 FilingRecords.claim）
  const mine = items.map((item) =>
    asked.includes(item.id) && item.ai_categories ? { ...item, ai_categories: item.ai_categories.filter((id) => id !== category) } : item,
  );
  const next = mine.map((item) => {
    if (!changed.includes(item.id)) return item;
    const now = item.categories ?? [];
    return { ...item, categories: add ? sorted([...now, category as number], categories) : now.filter((id) => id !== category) };
  });
  return { status: 200, body: { changed }, items: next, changed };
}

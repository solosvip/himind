// 放进分类（第 1 段第 13 张工单，照新原型 行为.js 的 catPicker 和 拖放.js 的 apply）：
// - 选分类的小面板（T、行上和详情工具栏的标签按钮、菜单的「放进分类」）：勾一下立即生效，那颗按钮轻轻一弹；结果就在眼前，不出提示条。
//   在面板里新建的：出提示条「已新建分类「…」并放进去」，撤销是连这个分类一起拿掉（新建和放进去算一步）。
// - 拖到侧栏的分类上：放进去，提示条「已把「…」放进「AI 工具」」带撤销（撤的是这一下新放进去的那几条；本来都在里面就没什么可撤）；
//   拖到「拖到这里新建分类」上：建一个「新分类」（有了就「新分类 2」）放进去，侧栏那一行马上变成输入框让人起名。
//   拖到「废纸篓」上：移到废纸篓（第 15 张工单，onTrash，和 ⌘⌫ 一样）；GitHub 的拖到「归档」上是归档。
//   拖到侧栏的「知识库」上：开「存到知识库」的小窗（onKb）。
// - 详情里分类那一行的 ×：从这个分类移出；AI 放的带小标记，点了确认（confirm，快速决策和技能第 12 张）；
//   「可能是」的点了就是放进去（file），× 是「不是」（refuse，第 13 张），出提示条带撤销：点错了那颗已经不在了。
// - 详情里「为什么收」那一行（第 14 张）：whyActions，跟着这一份一起交给详情。
// 放的那一下先改列表里装着的这一份（feed.patch），按钮马上变色；后台说没放成就改回去、提示条说为什么。侧栏的条数等后台说变了再数（useTallies）。
// 图片、GitHub 各有自己的一套分类（图片页第 02 张）：能挑哪些、新建在哪一套，都照这几条是哪个来源的（setOf）；几条用的不是同一套（全部来源的搜索结果里才有）时说要分开放。
// 放进、移出都进撤销记录（第 15 张工单，undo 模块）：⌘Z 和提示条撤的是同一份。
// 尚未归类那一页（待定第 31 张）：放进分类的那几条不再是尚未归类，马上离开列表、选中挪到下一条（和移到废纸篓一样，交给 away），
// 怎么放进去的都出提示条说放进了哪个分类、带撤销（撤销时放回来）。
import { categorySet, type Category, type Item, type Shell } from '../../bridge';
import { categoriesFor, categoryIcon, freshName, openCategoryPicker, type Categories, type ShownCategory } from '../../categories';
import { useItemDrag } from '../../drag';
import { findItem, type ItemsFeed } from '../../item-list';
import { celebrate, showToast } from '../../parts';
import { nameOf, recordUndo, undoFromToast, type UndoEntry } from '../../undo';
import type { Take } from './useTrash';
import { whyActions } from './whyActions';

const why = (reason: string, message: string) => (reason === 'offline' ? '无法连接后台' : message);

export function useFiling({
  shell,
  feed,
  categories,
  counts,
  onPeek,
  onTrash,
  onKb,
  dragIds,
  away,
}: {
  shell: Shell;
  feed: ItemsFeed;
  categories: Categories;
  /** 这个来源里各分类几条 */
  counts: ReadonlyMap<number, number>;
  onPeek(on: boolean): void;
  /** 拖到废纸篓上：移到废纸篓 */
  onTrash(items: readonly Item[], archive: boolean): void;
  /** 拖到侧栏的知识库上：开「存到知识库」的小窗 */
  onKb(items: readonly Item[]): void;
  /** 尚未归类那一页：放进分类的那几条交给它拿走（useTrash 的 take）；别的页不写 */
  away?: Take;
  /** 按住这一条拖起来时拖哪几条（多选着、按的是选着的：那几条，第 16 张工单） */
  dragIds(id: number): number[];
}) {
  /** 这几条都放进、都移出这个分类；没成回 false，成了回后台的撤销编号（什么都没变是 null） */
  async function fileOnly(items: readonly Item[], category: number, add: boolean): Promise<number | null | false> {
    if (!items.length) return null;
    const ids = items.map((item) => item.id);
    for (const item of items) {
      const now = item.categories.filter((one) => one !== category);
      feed.patch([item.id], { categories: add ? [...now, category] : now, aiCategories: item.aiCategories?.filter((one) => one !== category) });
    }
    const result = await shell.categories.file(ids, category, add);
    if (result.ok) return result.value.undo;
    for (const item of items) feed.patch([item.id], { categories: item.categories, aiCategories: item.aiCategories });
    showToast(`${add ? '放进分类失败' : '移出分类失败'}：${why(result.reason, result.message)}`, { icon: 'alert' });
    return false;
  }

  /** 点小标记确认 AI 放的：就是自己再放进去一次，标记没了；分类没变，不进撤销 */
  async function confirm(item: Item, category: number): Promise<void> {
    feed.patch([item.id], { aiCategories: item.aiCategories?.filter((one) => one !== category) });
    const result = await shell.categories.file([item.id], category, true);
    if (result.ok) return;
    feed.patch([item.id], { aiCategories: item.aiCategories });
    showToast(`确认分类失败：${why(result.reason, result.message)}`, { icon: 'alert' });
  }

  /** 「可能是」的那个不是：以后不再提这一条这个分类 */
  async function refuse(item: Item, category: ShownCategory): Promise<void> {
    feed.patch([item.id], { maybeCategories: item.maybeCategories?.filter((one) => one !== category.id) });
    const result = await shell.filing.refuse(item.id, category.id);
    if (!result.ok) {
      feed.patch([item.id], { maybeCategories: item.maybeCategories });
      showToast(`操作失败：${why(result.reason, result.message)}`, { icon: 'alert' });
      return;
    }
    const entry = recordUndo({ label: `不归入「${category.path}」`, items: [item.id], steps: [result.value.undo] });
    const actions = entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [];
    showToast(`不再建议归入「${category.path}」`, { icon: categoryIcon(category), actions });
  }

  /** 尚未归类那一页放进分类：那几条离开列表，提示条说放进了哪个分类；新建分类时 made 是先做的那一步（一起撤，提示条由新建的那里说）。没成回 false */
  async function fileAway(items: readonly Item[], category: Category, label: string, made?: number | null): Promise<UndoEntry | null | false> {
    let entry: UndoEntry | null | false = false;
    const ids = items.map((item) => item.id);
    await away!(items, () => shell.categories.file(ids, category.id, true), '放进分类失败', (value, back) => {
      entry = recordUndo({ label, items: ids, steps: made === undefined ? [value.undo] : [made, value.undo], after: back });
      const done = entry;
      const actions = done ? [{ label: '撤销', onClick: () => void undoFromToast(shell, done) }] : [];
      if (made === undefined) showToast(`已将${nameOf(items)}放进「${categories.pathOf(category)}」`, { icon: categoryIcon(category), actions });
    });
    return entry;
  }

  /** 放进、移出，记进撤销记录；没成回 false，成了回记下的那一步（什么都没变是 null） */
  async function file(items: readonly Item[], category: number, add: boolean): Promise<UndoEntry | null | false> {
    const named = categories.byId.get(category);
    if (away && add && named) return fileAway(items, named, `放进分类${nameOf(items)}`);
    const undo = await fileOnly(items, category, add);
    if (undo === false) return false;
    return recordUndo({ label: `${add ? '放进分类' : '移出分类'}${nameOf(items)}`, items: items.map((item) => item.id), steps: [undo] });
  }

  /** 这几条能放进哪些分类（它们的来源用的那一套）；用的不是同一套就说要分开放、回 null */
  function setOf(items: readonly Item[]): readonly Category[] | null {
    if (new Set(items.map((item) => categorySet(item.source))).size > 1) {
      showToast('图片和 GitHub 有单独的分类，请与其他来源的内容分开放入', { icon: 'alert' });
      return null;
    }
    return categoriesFor(items[0]!.source, categories.all ?? []);
  }

  /** 新建一个分类，把这几条放进去：两件事算一步撤销 */
  async function createWith(items: readonly Item[], name: string): Promise<(Category & { entry: UndoEntry | null }) | null> {
    const made = await categories.create(name, { record: false, source: items[0]!.source });
    if (!made) return null;
    const label = `新建分类「${made.value.name}」并放入`;
    if (away) {
      const filed = await fileAway(items, made.value, label, made.undo);
      return { ...made.value, entry: filed === false ? recordUndo({ label, items: items.map((item) => item.id), steps: [made.undo] }) : filed };
    }
    const filed = await fileOnly(items, made.value.id, true);
    const steps = [made.undo, filed === false ? null : filed];
    const entry = recordUndo({ label, items: items.map((item) => item.id), steps });
    return { ...made.value, entry };
  }

  /** 选分类的小面板，贴着 anchor */
  function pick(items: readonly Item[], anchor: HTMLElement) {
    const able = items.length > 0 && setOf(items);
    if (!able) return;
    openCategoryPicker(anchor, {
      categories: able,
      counts,
      targets: items.map((item) => ({ id: item.id, categories: item.categories })),
      onToggle: async (category, add) => {
        // 面板开着时这几条可能又变了：照列表里现在的样子放
        const now = items.map((item) => findItem(feed.snapshot(), item.id) ?? item);
        const ok = (await file(now, category.id, add)) !== false;
        if (ok) celebrate(anchor.querySelector('.icon') ?? anchor);
        return ok;
      },
      onCreate: async (name) => {
        const made = await createWith(items, name);
        if (made) {
          celebrate(anchor.querySelector('.icon') ?? anchor);
          const { entry } = made;
          const actions = entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [];
          showToast(`已新建分类「${made.name}」并放入`, { icon: categoryIcon(made), actions });
        }
        return made && { id: made.id, name: made.name, initials: made.initials, icon: made.icon, parent: made.parent };
      },
    });
  }

  const itemsOf = (ids: readonly number[]) => ids.flatMap((id) => findItem(feed.snapshot(), id) ?? []);

  const drag = useItemDrag({
    list: () => document.querySelector<HTMLElement>('.item-list'),
    idsFor: dragIds,
    card: (id) => {
      const item = findItem(feed.snapshot(), id);
      return item && { avatar: item.avatar, name: item.authorName, seed: item.authorHandle, text: item.lead.replace(/\n+/g, ' ').slice(0, 60) };
    },
    describe: (drop, target) => {
      if (drop.startsWith('cat:')) return { icon: categoryIcon(categories.byId.get(Number(drop.slice(4)))), text: `放进「${target.dataset.dropName ?? ''}」` };
      if (drop === 'newcat') return { icon: 'plus', text: '新建分类并放入' };
      if (drop === 'trash') return { icon: 'trash', text: '移到废纸篓' };
      if (drop === 'archive') return { icon: 'archive', text: '归档' };
      if (drop === 'kb') return { icon: 'book', text: '存到知识库' };
      return null;
    },
    onDrop: (drop, ids) => {
      const items = itemsOf(ids);
      if (drop === 'trash' || drop === 'archive') return onTrash(items, drop === 'archive');
      if (drop === 'kb') return onKb(items);
      if (drop === 'newcat') {
        // 新建在最上层：只躲开最上层的名字
        const able = items.length > 0 && setOf(items);
        if (!able) return;
        const name = freshName(able.filter((one) => one.parent === null).map((one) => one.name));
        void createWith(items, name).then((made) => made && categories.startRename(made.id));
        return;
      }
      const id = Number(drop.slice('cat:'.length));
      const category = categories.byId.get(id);
      if (!category) return;
      // 本来都在里面就没什么可撤销的（后台不回撤销编号）；尚未归类那一页 file 自己出了提示条
      void file(items, id, true).then((entry) => {
        if (entry === false || away) return;
        const actions = entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [];
        showToast(`已将${nameOf(items)}放进「${categories.pathOf(category)}」`, { icon: categoryIcon(category), actions });
      });
    },
    onPeek,
  });

  return { pick, file, confirm, refuse, why: whyActions({ shell, feed }), dragging: drag.dragging, dragOver: drag.over, dragLayer: drag.layer };
}

export type Filing = ReturnType<typeof useFiling>;

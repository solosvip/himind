// 分类这一份（第 1 段第 13 张工单，后台的 CategoryAPI）：有哪些、什么顺序，新建、改名、删掉、拖着排顺序；侧栏正在给哪个改名、新建。
// 图片、GitHub 各有自己的一套（图片页第 02 张）：后台一回给全部，侧栏只列正在看的那个来源用的那一套，新建、拖着排顺序都在这一套里。
// 一开始要一回，后台又在了再要一回，后台说名单变了（从窗口外面改的也说，待定第 140 张）再要一回。改完换上后台回的；拖着排顺序先照新顺序摆（松手就到位），没排成摆回去、再要一回。
// 删掉立即生效，不先问（DESIGN.md「反馈三档」）：提示条上「撤销」把它放回原来的位置、原来的编号，原来在里面的放回去。
// 新建、删掉都进撤销记录（第 15 张工单，undo 模块；后台记着怎么改回去）：⌘Z 和提示条撤的是同一份；撤了新建、删掉以后再要一遍分类。
// 改名、排顺序不进撤销记录（和新原型一样）。没改成的说为什么（名字重了、后台没开……）。
import { useEffect, useMemo, useRef, useState } from 'react';
import { categorySet, type Category, type Result, type Shell, type Undoable } from '../../bridge';
import { showToast } from '../../parts';
import { recordUndo, subscribeUndone, undoFromToast } from '../../undo';
import { added, categoriesFor, categoryPath, reordered } from './tree';

/** 侧栏里正在写名字的那一行：新建（在最后多一行输入框；写了 parent 的在它的子分类最后）、给一个改名 */
export type Editing = { kind: 'new'; parent?: number } | { kind: 'rename'; id: number } | null;

export interface Categories {
  /** 正在看的来源用的那一套，照侧栏的顺序；还没要到是 null */
  list: readonly Category[] | null;
  /** 各套的全部：认名字、看一条收藏在哪几个里用这一份 */
  all: readonly Category[] | null;
  byId: ReadonlyMap<number, Category>;
  /** 写给人看的名字：子分类连着上一层写（「提示词 › 写作」），不同的上一层下面可以同名，光写名字分不清（待定第 150 张） */
  pathOf(category: Category): string;
  editing: Editing;
  /** parent：建在哪个分类下面 */
  startNew(parent?: number): void;
  startRename(id: number): void;
  stopEditing(): void;
  /** 新建一个（排在同一层的最后；parent 是建在哪个分类下面；source 是给哪个来源的收藏用，不写是正在看的），记进撤销记录；
   * record 是 false 时不记，由用的地方和别的几步合成一步记（新建分类并放进去）。
   * 没建成说为什么、回 null */
  create(name: string, options?: { record?: boolean; parent?: number; source?: string }): Promise<Undoable<Category> | null>;
  rename(id: number, name: string): Promise<boolean>;
  /** 换图标；null 是改回照名字自动配 */
  setIcon(id: number, icon: string | null): Promise<boolean>;
  /** 改说明；null 是删掉 */
  setNote(id: number, note: string | null): Promise<boolean>;
  /** 删掉一个，提示条上能撤销。children 是连子分类一起删，不然子分类升到最上层。回原来在里面的那几条（没删成是 null） */
  remove(category: Category, children?: boolean): Promise<number[] | null>;
  /** 停用一个，连子分类一起（GitHub这条线第 17 张）：里面的搬到 to，null 是尚未归类；提示条上能撤销。回原来在里面的那几条（没停成是 null） */
  shelve(category: Category, to: Category | null): Promise<number[] | null>;
  /** 挪到同一层的第 to 个（上一层带着子分类一起走） */
  move(id: number, to: number): void;
  /** 挪到 parent 下面；null 是挪回最上层 */
  moveUnder(id: number, parent: number | null): Promise<void>;
}

const why = (result: Result<unknown>) => (result.ok ? '' : result.reason === 'offline' ? '无法连接后台' : result.message);

/** here：正在看哪个来源 */
export function useCategories(shell: Shell, here: string): Categories {
  const [all, setAll] = useState<readonly Category[] | null>(null);
  const [editing, setEditing] = useState<Editing>(null);
  // 异步回来时看最新的那一份
  const latest = useRef(all);
  latest.current = all;

  // 连着要几回，只认最后那一回；正拖着排顺序、后台还没回话时不换，免得闪回旧顺序（它排好了会再说一句）
  const turn = useRef(0);
  const ordering = useRef(0);
  const load = () => {
    const mine = (turn.current += 1);
    void shell.categories.list().then((result) => {
      if (result.ok && mine === turn.current && ordering.current === 0) setAll(result.value);
    });
  };

  useEffect(() => {
    load();
    const stop = shell.subscribe((event) => {
      if ((event.type === 'agent' && event.online) || event.type === 'categories' || (event.type === 'changed' && event.ids === null)) load();
    });
    // 撤了新建、删掉：分类变了，再要一遍
    const undone = subscribeUndone((change) => change.categories && load());
    return () => {
      stop();
      undone();
    };
    // 换了外框才重来
  }, [shell]);

  const byId = useMemo(() => new Map((all ?? []).map((one) => [one.id, one])), [all]);
  const set = categorySet(here);
  const list = useMemo(() => all && categoriesFor(here, all), [all, set]);

  const create: Categories['create'] = async (name, { record = true, parent, source = here } = {}) => {
    const result = await shell.categories.create(name, parent, categorySet(source) ?? undefined);
    if (!result.ok) {
      showToast(`新建失败：${why(result)}`, { icon: 'alert' });
      return null;
    }
    const made = result.value.value;
    setAll((was) => added(was ?? [], made));
    if (record) recordUndo({ label: `新建分类「${categoryPath(made, latest.current ?? [])}」`, items: [], steps: [result.value.undo] });
    return result.value;
  };

  async function rename(id: number, name: string): Promise<boolean> {
    const result = await shell.categories.rename(id, name);
    if (!result.ok) {
      showToast(`修改失败：${why(result)}`, { icon: 'alert' });
      return false;
    }
    setAll((was) => (was ?? []).map((one) => (one.id === id ? result.value : one)));
    return true;
  }

  async function setIcon(id: number, icon: string | null): Promise<boolean> {
    const result = await shell.categories.setIcon(id, icon);
    if (!result.ok) {
      showToast(`更换图标失败：${why(result)}`, { icon: 'alert' });
      return false;
    }
    setAll((was) => (was ?? []).map((one) => (one.id === id ? result.value : one)));
    return true;
  }

  async function setNote(id: number, note: string | null): Promise<boolean> {
    const result = await shell.categories.setNote(id, note);
    if (!result.ok) {
      showToast(`保存分类说明失败：${why(result)}`, { icon: 'alert' });
      return false;
    }
    setAll((was) => (was ?? []).map((one) => (one.id === id ? result.value : one)));
    return true;
  }

  async function remove(category: Category, children = false): Promise<number[] | null> {
    const result = await shell.categories.remove(category.id, children || undefined);
    if (!result.ok) {
      showToast(`删除失败：${why(result)}`, { icon: 'alert' });
      return null;
    }
    const path = categoryPath(category, latest.current ?? []);
    setAll((was) =>
      (was ?? [])
        .filter((one) => one.id !== category.id && !(children && one.parent === category.id))
        .map((one) => (one.parent === category.id ? { ...one, parent: null } : one)),
    );
    const { value: had, undo } = result.value;
    const entry = recordUndo({ label: `删除分类「${path}」`, items: had, steps: [undo] });
    showToast(`已删除分类「${path}」`, { icon: 'trash', actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
    return had;
  }

  async function shelve(category: Category, to: Category | null): Promise<number[] | null> {
    const result = await shell.categories.shelve(category.id, to?.id ?? null);
    if (!result.ok) {
      showToast(`停用失败：${why(result)}`, { icon: 'alert' });
      return null;
    }
    const { value: had, undo } = result.value, now = latest.current ?? [], path = categoryPath(category, now);
    const entry = recordUndo({ label: `停用分类「${path}」`, items: had, steps: [undo] });
    const moved = had.length ? `，${had.length} 个项目移到${to ? `「${categoryPath(to, now)}」` : '尚未归类'}` : '';
    showToast(`已停用「${path}」${moved}`, { icon: 'archive', actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
    setAll((was) => (was ?? []).filter((one) => one.id !== category.id && one.parent !== category.id));
    return had;
  }

  async function moveUnder(id: number, parent: number | null) {
    const result = await shell.categories.move(id, parent);
    if (result.ok) return setAll(result.value);
    showToast(`移动失败：${why(result)}`, { icon: 'alert' });
    load();
  }

  function move(id: number, to: number) {
    const now = latest.current;
    if (!now) return;
    // 只在它自己那一套里挪，别的几套原地不动
    const own = now.filter((one) => one.source === byId.get(id)?.source);
    const next = reordered(own, id, to);
    const rest = next.values();
    setAll(now.map((one) => (own.includes(one) ? rest.next().value! : one)));
    turn.current += 1;
    ordering.current += 1;
    void shell.categories.order(next.map((one) => one.id)).then((result) => {
      ordering.current -= 1;
      if (result.ok) return setAll(result.value);
      showToast(`顺序保存失败：${why(result)}`, { icon: 'alert' });
      setAll(now);
      load();
    });
  }

  return {
    list,
    all,
    byId,
    pathOf: (category) => categoryPath(category, all ?? []),
    editing,
    startNew: (parent) => setEditing({ kind: 'new', parent }),
    startRename: (id) => setEditing({ kind: 'rename', id }),
    stopEditing: () => setEditing(null),
    create,
    rename,
    setIcon,
    setNote,
    remove,
    shelve,
    move,
    moveUnder,
  };
}

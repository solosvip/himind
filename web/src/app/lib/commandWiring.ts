// ⌘K 接到窗口上（第 1 段第 19 张工单，从 App.tsx 拆出来）：面板要的（对哪几条、侧栏开没开、收过哪些来源、作者、分类各几条），
// 选了一行交给谁做：对开着的这条做的事和列表上按的键是同一件事（listKey）；去哪里像从侧栏切过去（不出「‹」）；
// 搜到的内容到它那个来源的全部里打开、滚到它（useBrowse 的 reach）；「在全部内容中搜索」去搜索结果（和搜索面板回车一样记一步）。
// 全部来源一起搜的结果页（搜索第 08 张）不是哪个来源：在那里 ⌘K 搜内容、「在全部内容中搜索」照全部来源，搜到的到它自己那个来源里打开；
// 废纸篓、分类的条数照收过的第一个来源（没有「全部来源的废纸篓」）；作者是各来源的（authors 带着来源）。
import type { Author, Item, Shell, Tallies } from '../../bridge';
import type { Categories } from '../../categories';
import type { Act, CommandPaletteProps, ItemAct } from '../../command-palette';
import { navGo, reachItem, searchPage } from '../../nav';
import { NO_QUERY, writeQuery } from '../../search';
import { ALL_SOURCES, originalLabel, SOURCES, sourceById } from '../../sources';
import type { ListKey } from './listKeys';
import { openOriginal } from './openOriginal';

export interface CommandWiring {
  shell: Shell;
  /** 现在在哪个来源（设置里是收过的第一个） */
  source: string;
  /** 按键对的那几条（开着的那条、选着的那几条） */
  chosen: readonly Item[];
  sidebarShown: boolean;
  /** 收过东西的来源 */
  collected: ReadonlySet<string>;
  /** 作者（带着是哪个来源的：全部来源一起搜时是各来源的） */
  authors: readonly { source: string; author: Author }[];
  categories: Categories;
  tallies: Tallies | null;
  listKey(which: ListKey): void;
  toggleSidebar(): void;
  openSettings(): void;
  reach(page: string, id: number): void;
}

const KEYS: Record<Exclude<ItemAct, 'original'>, ListKey> = { star: 'star', read: 'read', file: 'file', copy: 'copy', kb: 'kb' };

export function commandPaletteProps(w: CommandWiring): CommandPaletteProps {
  const [one] = w.chosen;
  /** 废纸篓、分类的条数照哪个来源：全部来源一起搜时是收过的第一个 */
  const home = w.source === ALL_SOURCES.id ? (SOURCES.find((s) => w.collected.has(s.id))?.id ?? SOURCES[0].id) : w.source;
  const counts = new Map((w.tallies?.categories ?? []).filter((tally) => tally.source === home).map((tally) => [tally.category, tally.count]));
  const onAct = (act: Act) => {
    // 打开原帖对选着的那一条（列表上的 O 只认详情开着的那条；在 ⌘K 里详情关着、灰块选着一条也算）
    if (act.kind === 'item') {
      if (act.act !== 'original') w.listKey(KEYS[act.act]);
      else if (one) openOriginal(w.shell, one);
    } else if (act.kind === 'sidebar') w.toggleSidebar();
    else if (act.kind === 'newCategory') {
      // 新建的分类在侧栏里起名字：侧栏藏着先拿出来
      if (!w.sidebarShown) w.toggleSidebar();
      w.categories.startNew();
    } else if (act.kind === 'settings') w.openSettings();
    else if (act.kind === 'go') navGo(act.page, { root: true });
    else if (act.kind === 'open') reachItem(w.reach, act.source, act.id);
    else navGo(searchPage(w.source, writeQuery({ ...NO_QUERY, q: act.q })));
  };
  return {
    shell: w.shell,
    source: w.source,
    data: {
      target: one
        ? {
            title: one.lead,
            count: w.chosen.length,
            starred: w.chosen.every((item) => item.starred),
            read: w.chosen.every((item) => item.read),
            original: { label: originalLabel(sourceById(one.source)), icon: 'external' },
            kb: !w.shell.later || one.trashed ? undefined : w.chosen.length === 1 && one.kb !== undefined ? ('view' as const) : ('add' as const),
          }
        : null,
      kb: w.shell.later,
      sidebarShown: w.sidebarShown,
      sources: SOURCES.map((one) => one.id).filter((id) => w.collected.has(id)),
      source: home,
      authors: w.authors,
      categories: (w.categories.list ?? []).map((category) => ({ category, count: counts.get(category.id) ?? 0 })),
    },
    onAct,
  };
}

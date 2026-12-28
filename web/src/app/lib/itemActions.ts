// 对哪几条做什么（从 App.tsx 拆出来）：列表的按键（listKeys.ts 认的 ↑↓ 空格 ↩ O U S T ⌘⌫ ⌘C）、行上的按钮、「更多」和右键菜单（itemMenu）、
// 多选时的批量工具栏（Picked.tsx）都在这里接到标记（useMarks）、放进分类（useFiling）、废纸篓（useTrash）、复制路径给 AI（copyPaths）、
// 下载到资料库和删除已下载的、导出（media-files）、
// 写中文介绍（writeIntro）、转文字（transcribeItems）、现在处理（processItems，打开了语义搜索才有）、整理提示词（prompts 模块）上。
// 对哪几条（第 16 张工单）：多选着时按键、批量工具栏对选着的那几条；行上的按钮、右键点的是选着的那几条里的一条也对那几条，
// 点的是没选着的那条只对它（右键时它外面一圈框，选中不变）。不是多选时按键对选中的那条（详情开着的那条，关上以后还选着的那条）。
import type { Item, MediaFiles, WindowShell } from '../../bridge';
import { findItem, zoomBy, zoomTo, type FeedState, type RowActions } from '../../item-list';
import { downloadItems, exportItems, filesOf, removeItemFiles } from '../../media-files';
import { openMenu, type MenuAnchor, type MenuEntry } from '../../parts';
import { gatherPrompts, promptsShown } from '../../prompts';
import { openSaveToLibrary } from '../../save-to-library';
import { copyPaths } from './copyPaths';
import { itemMenu } from './itemMenu';
import { listVideo } from './listVideo';
import { openOriginal, revealInFinder } from './openOriginal';
import { processItems } from './processItems';
import { drawCovers } from './redrawCover';
import { transcribeItems } from './transcribeItems';
import { askIntroEdit } from '../../project-detail';
import { writeIntro } from './writeIntro';
import { isStep, type ListKey } from './listKeys';
import type { PickedRun } from './Picked';
import type { useBrowse } from './useBrowse';
import type { usePicking } from './usePicking';

type Items = readonly Item[];

export interface ItemActionsInput {
  shell: WindowShell;
  items: FeedState;
  /** 这一页是不是一个列表（设置、作者目录不是） */
  listed: boolean;
  /** 详情开着的那条 */
  detail: number | null;
  browse: ReturnType<typeof useBrowse>;
  picking: ReturnType<typeof usePicking>;
  marks: { toggleStar(items: Items): void; toggleRead(items: Items): void; toggleWithheld(items: Items): void };
  filing: { pick(items: Items, anchor: HTMLElement): void };
  bin: { trash(items: Items, back: boolean): Promise<void>; archive(items: Items): Promise<void>; purge(items: Items): Promise<void> };
  openAuthor(item: Item): void;
  closeDetail(): void;
  /** 在图片墙上点开的那张大图（图片页第 01 张）：开着时 ↑↓ 滚它、↩ 也是缩回去、调大小的键不管；不在图片墙上是 null */
  photo: { open: boolean; scroll(dir: 1 | -1): void } | null;
  /** 按了 ↑↓：焦点回到列表 */
  onStep(): void;
  /** 到设置的哪一页：转写、写介绍、重做封面还没选模型时，提示条上的按钮去那里 */
  openTab(tab: string): void;
  /** 打开了语义搜索：菜单里有「现在处理」（搜索第 06 张） */
  semantic: boolean;
}

export function itemActions(input: ItemActionsInput) {
  const { shell, items, listed, detail, browse, picking, marks, filing, bin, openAuthor, closeDetail, onStep } = input;
  const { openTab, semantic, photo } = input;
  const pickModel = () => openTab('AI 功能');
  const many = picking.picked.length > 0;
  const selected = listed ? findItem(items, browse.selectedId) : null;
  // 按键对哪几条
  const chosen: Items = many ? picking.picked : selected ? [selected] : [];
  const trash = (targets: Items, back: boolean) => void bin.trash(targets, back);
  const purge = (targets: Items) => void bin.purge(targets);
  const redraw = (targets: Items) => void drawCovers(shell, targets, openTab);
  const copy = (targets: Items) => void copyPaths(shell, targets);

  // T、菜单的「放进分类」：小面板贴着批量工具栏上的标签按钮（多选时），不然贴着那一行的（滚出去了就贴着详情工具栏上的）
  const fileFrom = (targets: Items) => {
    const [one] = targets;
    // 大图盖着墙时，墙上那一格的按钮在，但看不见
    const anchor =
      one &&
      ((targets.length > 1 && document.querySelector<HTMLElement>('.list-pane .tb [data-act="cat"]')) ||
        (!photo?.open && document.querySelector<HTMLElement>(`[data-item-id="${one.id}"] [data-act="cat"]`)) ||
        document.querySelector<HTMLElement>('.detail-body [data-act="cat"]'));
    if (anchor) filing.pick(targets, anchor);
  };

  const listKey = (which: ListKey) => {
    if (photo?.open) {
      if (which === 'up' || which === 'down') return photo.scroll(which === 'down' ? 1 : -1);
      if (which === 'open') return closeDetail();
      if (which === 'larger' || which === 'smaller' || which === 'normal') return;
    }
    if (isStep(which)) onStep();
    // 调大小只有图片墙有
    if (!photo && (which === 'larger' || which === 'smaller' || which === 'normal')) return;
    if (which === 'normal') return zoomTo('start');
    if (which === 'larger' || which === 'smaller') return zoomBy(which === 'larger' ? 1 : -1);
    // O 只对一条：开着的那条的原帖
    if (which === 'original') {
      const open = findItem(items, detail);
      if (!many && open) openOriginal(shell, open);
    } else if (which === 'read') chosen.length && marks.toggleRead(chosen);
    else if (which === 'star') chosen.length && marks.toggleStar(chosen);
    else if (which === 'file') chosen.length && fileFrom(chosen);
    else if (which === 'copy') copy(chosen);
    else if (which === 'kb') openSaveToLibrary(chosen);
    // ⌘⌫：废纸篓里的是彻底删除（先确认，和访达一样）
    else if (which === 'trash') chosen.length && (chosen.every((item) => item.trashed) ? purge(chosen) : trash(chosen, false));
    else if (!many) browse.key(which);
    else if (isStep(which)) picking.step(which);
    // 多选着按空格、↩：详情关着就打开（里面是叠起来的卡片），开着时空格关上
    else if (detail !== null) which === 'toggle' && closeDetail();
    else if (picking.lead !== null) {
      // 图片墙上点开的是一张图，没有叠起来的卡片：退回只看这一张
      if (photo) picking.clear();
      browse.open(picking.lead);
    }
  };

  const menuOf = (targets: Items, files: MediaFiles, prompts: boolean) =>
    itemMenu(targets, {
      open: (item) => {
        browse.open(item.id);
        browse.list.current?.reveal(item.id);
      },
      original: (item) => openOriginal(shell, item),
      reveal: (item) => revealInFinder(shell, item),
      author: openAuthor,
      toggleRead: marks.toggleRead,
      toggleStar: marks.toggleStar,
      toggleWithheld: marks.toggleWithheld,
      file: fileFrom,
      copy,
      trash,
      archive: (targets) => void bin.archive(targets),
      purge,
      kb: openSaveToLibrary,
      files,
      download: (targets) => void downloadItems(shell, targets),
      removeFiles: (targets) => void removeItemFiles(shell, targets, files),
      export: exportItems,
      transcribe: (targets) => void transcribeItems(shell, targets, pickModel),
      redraw,
      intro: (item) => void writeIntro(shell, item, pickModel),
      editIntro: (item) => {
        askIntroEdit(item.id);
        browse.open(item.id);
        browse.list.current?.reveal(item.id);
      },
      prompts: prompts ? (targets) => void gatherPrompts(shell, targets, pickModel) : undefined,
      process: semantic ? (targets) => void processItems(shell, targets) : undefined,
    });
  // extra：详情里右键点在图、视频上多的几项（看大图、存图、下载视频，待定第 48 张），放在这一条的菜单前面、隔一条线。
  // 打开前先问后台这几条的图片和视频下没下（菜单写「下载」还是「删除已下载的」照它，下载与导出第 03 张；后台在本机，平时几毫秒就回）
  const showMenu = async (targets: Items, at: MenuAnchor, ring?: HTMLElement, extra: readonly MenuEntry[] = []) => {
    const menu = menuOf(targets, ...(await Promise.all([filesOf(shell, targets), promptsShown(shell)])));
    openMenu(at, extra.length > 0 ? [...extra, { kind: 'separator' }, ...menu] : menu, { align: at instanceof HTMLElement ? 'end' : 'start', target: ring });
  };

  const { targets } = picking;
  const rowActions: RowActions = {
    star: (item) => marks.toggleStar(targets(item)),
    file: (item, button) => filing.pick(targets(item), button),
    more: (item, button) => showMenu(targets(item), button),
    author: openAuthor,
    video: (item, tile) => listVideo(shell, item, tile),
    restore: (item) => trash(targets(item), true),
    purge: (item) => purge(targets(item)),
  };

  const pickedRun: PickedRun = {
    star: marks.toggleStar,
    file: (targets, button) => filing.pick(targets, button),
    copy,
    redraw,
    trash,
    purge,
    more: (targets, button) => showMenu(targets, button),
    kb: openSaveToLibrary,
    cancel: () => void picking.cancel(),
  };

  // chosen：按键对的那几条，⌘K 里「对开着的这条做的事」也对它们（第 19 张工单）
  return { listKey, showMenu, rowActions, pickedRun, chosen };
}

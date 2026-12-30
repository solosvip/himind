// 几栏怎么分宽度（DESIGN.md「布局」）：开着详情时列表是阅读的最佳宽度（648），窗口变窄时它不动——
// 先缩详情（到 460），再收起侧栏；两栏都放不下时一次只显示一栏：详情盖上来铺满，关掉回到列表。窗口变宽时反过来。
// 列表有一个「想要的宽度」（默认 648，拖分隔线可以改）；拖宽的那截在详情缩到最窄以后、收侧栏之前让掉。
// 列表最窄 400（list-min-w）；侧栏收起时列表工具栏左边还要放红绿灯和「显示侧栏」，最窄再宽出那一截（拖窄了的照样让到这）。
// 公众号原版也像推文（2026-12-16 用户定，公众号这条线第 22 张）：列表 648 不动，详情吃掉剩下的，原版停在详情正中、还是原版那么宽（680）；
// 窗口变窄时先让掉详情比原版多出来的，再缩列表（到 456，工具栏放得下；侧栏收起时左边还要放红绿灯和「显示侧栏」，再宽出那一截）保住原版，
// 再收起侧栏，还不够才缩原版（到 460）。别的来源拖出来的列表宽度在这里不管；分隔线照样能拖（2026-12-09 用户定），
// 拖的是列表多宽、单独记，连着记下当时原版那一栏多宽：拖窄了原版的，窗口变窄时保住的是拖出来的那么宽，不弹回 680。
// GitHub 反过来（2026-12-27 用户定）：墙是主角，详情就 552（detail-project-w），窗口多宽多出来的都给墙；
// 窗口变窄时先缩墙（到 648），再缩详情（到 460），再收起侧栏，和别的来源在同一个地方跨过去。拖分隔线单独记，保住的是拖出来的详情多宽。
// 没开详情时那一栏也有最窄：列表不窄过 list-min-w，设置不窄过 settings-min-w（设置照 settings-w 排，再窄下拉框、按钮就掉到文字下面）；
// 窄过它侧栏自己收起，不把一行推文挤成一条、不把设置挤成一格一格（待定第 77 张，2026-12-05 用户定设置 600）。
// 纸上的位置：侧栏离窗口边 win-inset，列表离侧栏 panel-gap + block-inset（侧栏收起时离窗口边 win-inset + block-inset），
// 列表和详情之间一条 block-inset 宽的缝（中间画细线），详情一直铺到窗口右边。
// 只剩详情一栏时（盖上来、铺满窗口阅读）详情从窗口最左边铺到最右边，正文在窗口正中：左边留着边像一道空隙，正文还偏右（2026-12-05 用户定）。

export interface LayoutSizes {
  winInset: number;
  sidebarW: number;
  panelGap: number;
  blockInset: number;
  listSplitW: number;
  /** 列表最窄（list-min-w），拖分隔线最窄拖到这 */
  listMinW: number;
  detailMinW: number;
  /** 公众号原版那一栏（detail-page-w） */
  pageW: number;
  /** 公众号原版时列表最窄（list-page-min-w） */
  pageListMinW: number;
  /** GitHub 点开一个项目时详情多宽（detail-project-w） */
  projectW: number;
  /** 侧栏收起时列表工具栏左边多让出的：红绿灯和「显示侧栏」 */
  bareRoom: number;
  /** 设置那一栏最窄（settings-min-w） */
  settingsMinW: number;
}

export interface Layout {
  sidebar: 'open' | 'closed';
  /** none：没开详情；split：列表、详情两栏；overlay：一次只显示一栏，详情盖在列表上；full：铺满窗口阅读；
   *  photo：图片墙上点开的一张，占满列表那一栏（侧栏照旧，铺满窗口时才收） */
  mode: 'none' | 'split' | 'overlay' | 'full' | 'photo';
  /** 列表多宽（none、overlay、photo 时列表铺满，是 null；full 时让开，是 0） */
  list: number | null;
  detail: number;
}

export interface LayoutInput {
  /** 窗口多宽 */
  width: number;
  sizes: LayoutSizes;
  /** 你要侧栏开着（⌥⌘S、点「隐藏侧栏」改它）；放不下时照样收起，放得下了再回来 */
  sidebarWanted: boolean;
  detailOpen: boolean;
  full: boolean;
  /** 在图片墙上：点开一张不分栏 */
  photo: boolean;
  /** 拖分隔线拖出来的列表宽度；null 是没拖过（双击分隔线回到这里） */
  listWanted: number | null;
  /** 公众号原版时拖分隔线拖出来的（单独记，和 listWanted 互不相干）：列表多宽，和拖完那一下原版那一栏多宽；null 是没拖过 */
  pageWanted: PageWanted | null;
  /** 在 GitHub 里拖出来的（也单独记）；null 是没拖过 */
  projectWanted: PageWanted | null;
  /** 在公众号的列表里，点开的是存下来的原版：窗口变窄时先保住原版那么宽。全部来源一起的列表里点开公众号照常分，
   *  免得上下换一条时分界跳来跳去 */
  original: boolean;
  /** 在 GitHub 里：详情定宽，多出来的给墙 */
  project: boolean;
  /** 在设置里：那一栏最窄照 settings-min-w，不照列表的 */
  settings: boolean;
  /** 看着报告：没开详情，放得下两栏时右边也占着，列凭哪几条写的 */
  beside: boolean;
}

/** 公众号原版、GitHub 时拖出来的：列表多宽，拖完那一下详情多宽 */
export interface PageWanted {
  list: number;
  detail: number;
}

/** 侧栏右边一共多宽：列表那一栏从左边起，到窗口右边 */
export const stageWidth = (width: number, s: LayoutSizes, sidebar: boolean) => width - s.winInset - s.blockInset - (sidebar ? s.sidebarW + s.panelGap : 0);
/** 图片墙铺满时照多宽排（两边各让 row-x）：侧栏收着时从窗口边算起，左右一样宽 */
export const wallWidth = (width: number, s: LayoutSizes, sidebar: boolean) => (sidebar ? stageWidth(width, s, true) : width);

type Split = { list: number; detail: number } | null;
/** 这么宽的地方怎么分；bare：侧栏已经收了（再放不下就一次只显示一栏） */
type Fit = (w: number, bare: boolean) => Split;

export function computeLayout(input: LayoutInput): Layout {
  const { width, sizes: s, sidebarWanted, detailOpen, full, photo, settings, beside } = input;
  const stage = (open: boolean) => stageWidth(width, s, open);
  const least = settings ? s.settingsMinW : s.listMinW;
  const roomy = sidebarWanted && stage(true) >= least;
  const none: Layout = { sidebar: roomy ? 'open' : 'closed', mode: 'none', list: null, detail: 0 };
  if (!detailOpen && !beside) return none;
  if (photo) return { sidebar: roomy && !full ? 'open' : 'closed', mode: 'photo', list: null, detail: wallWidth(width, s, roomy && !full) };
  if (full && detailOpen) return { sidebar: 'closed', mode: 'full', list: 0, detail: width };
  const fit = input.project ? fitProject(s, input.projectWanted) : input.original ? fitPage(s, input.pageWanted) : fitList(s, input.listWanted);
  const withSidebar = sidebarWanted ? fit(stage(true), false) : null;
  if (withSidebar) return { sidebar: 'open', mode: 'split', ...withSidebar };
  const without = fit(stage(false), true);
  if (without) return { sidebar: 'closed', mode: 'split', ...without };
  return detailOpen ? { sidebar: 'closed', mode: 'overlay', list: null, detail: width } : none;
}

/** 列表最窄；bare：侧栏收着——左边还要放红绿灯和「显示侧栏」，再宽出那一截；original：公众号原版时照 list-page-min-w（拖分隔线、分宽度都照它） */
export const listMin = (s: LayoutSizes, bare: boolean, original = false) => (original ? s.pageListMinW : s.listMinW) + (bare ? s.bareRoom : 0);

/** 列表想要多宽就多宽（拖窄了照拖的、不窄过最窄，拖宽的那截先让掉、不窄过 648），详情吃掉剩下的、不窄过最窄 */
const fitList = (s: LayoutSizes, listWanted: number | null): Fit => {
  const wanted = listWanted ?? s.listSplitW;
  return (w, bare) => {
    const keep = Math.max(listMin(s, bare), Math.min(wanted, s.listSplitW));
    const list = Math.max(keep, Math.min(wanted, w - s.blockInset - s.detailMinW));
    const detail = w - s.blockInset - list;
    return detail >= s.detailMinW ? { list, detail } : null;
  };
};

/** 列表想要多宽就多宽（没拖过是 648），详情吃掉剩下的；详情不够原版那么宽（拖窄过原版的照拖的）时先缩列表、不窄过最窄，
 *  再收侧栏；bare：侧栏已经收了——列表最窄再宽出红绿灯和「显示侧栏」那一截，这时原版才能缩（到最窄） */
const fitPage = (s: LayoutSizes, pageWanted: PageWanted | null): Fit => {
  const wanted = pageWanted?.list ?? s.listSplitW;
  const keep = Math.min(s.pageW, pageWanted?.detail ?? s.pageW);
  return (w, bare) => {
    const room = w - s.blockInset;
    const list = Math.max(listMin(s, bare, true), Math.min(wanted, room - keep));
    const detail = room - list;
    return detail >= (bare ? s.detailMinW : keep) ? { list, detail } : null;
  };
};

/** GitHub：详情想要多宽就多宽（没拖过是 552），墙吃掉剩下的；放不下时墙先缩到 648（拖得比它窄的照拖的），再缩详情、不窄过最窄 */
const fitProject = (s: LayoutSizes, wanted: PageWanted | null): Fit => {
  const keep = wanted?.detail ?? s.projectW;
  const least = Math.min(s.listSplitW, wanted?.list ?? s.listSplitW);
  return (w, bare) => {
    const room = w - s.blockInset;
    const list = Math.max(listMin(s, bare), least, room - keep);
    const detail = room - list;
    return detail >= s.detailMinW ? { list, detail } : null;
  };
};

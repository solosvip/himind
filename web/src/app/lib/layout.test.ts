import { describe, expect, it } from 'vitest';
import { computeLayout, listMin, type LayoutSizes } from './layout';

// 令牌区的数（DESIGN.md「骨架」）：窗口边 8，侧栏 272、后面隔 8，列表离侧栏再留 8，开着详情时列表 648、详情最窄 460，
// 列表最窄 400、设置那一栏最窄 600；公众号原版那一栏 680、这时列表最窄 456，侧栏收起时列表工具栏左边多让 98（红绿灯 80 加「显示侧栏」38 和后面的 8，减去平时的 28）
const sizes: LayoutSizes = {
  winInset: 8, sidebarW: 272, panelGap: 8, blockInset: 8, listSplitW: 648, listMinW: 400, detailMinW: 460,
  pageW: 680, pageListMinW: 456, projectW: 552, bareRoom: 98, settingsMinW: 600,
};
const at = (width: number, more: Partial<Parameters<typeof computeLayout>[0]> = {}) =>
  computeLayout({ width, sizes, sidebarWanted: true, detailOpen: true, full: false, photo: false, listWanted: null, pageWanted: null,
    projectWanted: null, original: false, project: false, settings: false, beside: false, ...more,
  });

describe('几栏怎么分宽度', () => {
  it('没开详情：列表铺满，侧栏照你要的开着或收着', () => {
    expect(at(900, { detailOpen: false })).toEqual({ sidebar: 'open', mode: 'none', list: null, detail: 0 });
    expect(at(900, { detailOpen: false, sidebarWanted: false }).sidebar).toBe('closed');
  });

  it('没开详情的列表：侧栏开着时那一栏窄过列表最窄（400）就收起，放得下了自己回来', () => {
    // 防：最窄的窗口（520）开着侧栏，列表只剩 224、一行推文挤成一条（待定第 77 张）
    const page = (width: number, more: Partial<Parameters<typeof computeLayout>[0]> = {}) => at(width, { detailOpen: false, ...more });
    const fits = 8 + 272 + 8 + 8 + 400;
    expect(page(fits)).toEqual({ sidebar: 'open', mode: 'none', list: null, detail: 0 });
    expect(page(fits - 1)).toEqual({ sidebar: 'closed', mode: 'none', list: null, detail: 0 });
    expect(page(520).sidebar).toBe('closed');
    expect(page(1440, { sidebarWanted: false }).sidebar).toBe('closed');
  });

  it('设置：侧栏开着时那一栏窄过 600 就收起，放得下了自己回来（列表照旧 400）', () => {
    // 防：设置那一栏挤到 400，选模型的下拉框、「使用 ChatGPT 登录」掉到文字下面，说明折成三行（待定第 77 张，2026-12-05 用户定 600）
    const page = (width: number, more: Partial<Parameters<typeof computeLayout>[0]> = {}) => at(width, { detailOpen: false, settings: true, ...more });
    const fits = 8 + 272 + 8 + 8 + 600;
    expect(page(fits)).toEqual({ sidebar: 'open', mode: 'none', list: null, detail: 0 });
    expect(page(fits - 1)).toEqual({ sidebar: 'closed', mode: 'none', list: null, detail: 0 });
    expect(page(1440, { sidebarWanted: false }).sidebar).toBe('closed');
    expect(at(fits - 1, { detailOpen: false }).sidebar).toBe('open');
  });

  it('1440 宽（13 寸）：侧栏、列表 648、详情同时放得下', () => {
    // 防：13 寸屏上开详情就把侧栏挤掉（DESIGN.md「布局」）
    const l = at(1440);
    expect(l).toEqual({ sidebar: 'open', mode: 'split', list: 648, detail: 1440 - 8 - 272 - 8 - 8 - 648 - 8 });
    expect(l.detail).toBeGreaterThanOrEqual(460);
  });

  it('窗口变窄：先缩详情，列表始终 648', () => {
    // 防：窗口一窄就先压列表，推文一行的字数跟着变
    const wide = at(1600), narrow = at(1440);
    expect(wide.list).toBe(648);
    expect(narrow.list).toBe(648);
    expect(narrow.detail).toBeLessThan(wide.detail);
  });

  it('详情缩到 460 还放不下：收起侧栏，详情变宽补上', () => {
    const l = at(1400);
    expect(l.sidebar).toBe('closed');
    expect(l.mode).toBe('split');
    expect(l.list).toBe(648);
    expect(l.detail).toBe(1400 - 8 - 8 - 648 - 8);
  });

  it('收起侧栏也放不下两栏：一次只显示一栏，详情盖上来从窗口最左边铺到最右边，列表不压窄', () => {
    // 防：把列表压窄，或者详情只盖一半、把列表的字拦腰挡住；
    // 详情左边留 16 的边，像一道空隙，正文也比窗口正中偏右 8（2026-12-05 改）
    const l = at(1100);
    expect(l).toEqual({ sidebar: 'closed', mode: 'overlay', list: null, detail: 1100 });
  });

  it('两栏的分界正好在 列表 + 缝 + 详情最窄 那里', () => {
    const edge = 8 + 8 + 648 + 8 + 460;
    expect(at(edge).mode).toBe('split');
    expect(at(edge - 1).mode).toBe('overlay');
    const withSidebar = edge + 272 + 8;
    expect(at(withSidebar).sidebar).toBe('open');
    expect(at(withSidebar - 1).sidebar).toBe('closed');
  });

  it('侧栏你收起了：窗口再宽也不自己展开', () => {
    expect(at(1800, { sidebarWanted: false }).sidebar).toBe('closed');
  });

  it('分隔线拖宽了：窗口变窄时详情缩到最窄，再让掉拖宽的那截，最后才收侧栏；列表不窄过 648', () => {
    // 防：拖宽以后窗口一窄就先收侧栏、或者列表被压回去时窄过最佳宽度
    expect(at(1800, { listWanted: 800 }).list).toBe(800);
    const squeezed = at(1440, { listWanted: 800 });
    expect(squeezed).toEqual({ sidebar: 'open', mode: 'split', list: 676, detail: 460 });
    expect(at(1412, { listWanted: 800 })).toMatchObject({ sidebar: 'open', list: 648, detail: 460 });
    expect(at(1411, { listWanted: 800 }).sidebar).toBe('closed');
  });

  it('分隔线拖窄了：列表就按拖的宽度', () => {
    expect(at(1440, { listWanted: 500 }).list).toBe(500);
  });

  it('侧栏收着时拖窄了：列表最窄再宽出红绿灯和「显示侧栏」那一截，侧栏开回来照拖的宽度（待定第 101 张）', () => {
    // 防：侧栏收着时拖到最窄 400，列表工具栏左边让了红绿灯和「显示侧栏」，搜索按钮顶出列表、压在分隔线上
    expect(at(1440, { listWanted: 400, sidebarWanted: false })).toMatchObject({ sidebar: 'closed', mode: 'split', list: 400 + 98 });
    expect(at(1440, { listWanted: 450, sidebarWanted: false }).list).toBe(400 + 98);
    expect(at(1440, { listWanted: 520, sidebarWanted: false }).list).toBe(520);
    expect(at(1440, { listWanted: 400 }).list).toBe(400);
    // 窗口窄、侧栏放不下自己收了：也照收着算，详情不够最窄时一次只显示一栏
    expect(at(1000, { listWanted: 400 })).toMatchObject({ sidebar: 'closed', mode: 'split', list: 498, detail: 1000 - 8 - 8 - 498 - 8 });
    expect(at(950, { listWanted: 400 }).mode).toBe('overlay');
  });

  it('铺满窗口阅读：侧栏和列表让开，整张纸都是详情，从窗口最左边铺到最右边', () => {
    // 防：左边留 16，正文比窗口正中偏右 8（2026-12-05）
    expect(at(1440, { full: true })).toEqual({ sidebar: 'closed', mode: 'full', list: 0, detail: 1440 });
  });

  it('图片墙上点开一张：不分栏，侧栏照旧，图占满墙那么宽；铺满窗口时侧栏才让开', () => {
    // 防：点开一张墙先缩成窄窄一条、侧栏自己收起来
    const wall = 1440 - 8 - 272 - 8 - 8;
    expect(at(1440, { photo: true })).toEqual({ sidebar: 'open', mode: 'photo', list: null, detail: wall });
    expect(at(700, { photo: true }).sidebar).toBe(at(700, { detailOpen: false }).sidebar);
    expect(at(1440, { photo: true, sidebarWanted: false })).toEqual({ sidebar: 'closed', mode: 'photo', list: null, detail: 1440 });
    expect(at(1440, { photo: true, full: true })).toEqual({ sidebar: 'closed', mode: 'photo', list: null, detail: 1440 });
    // 没点开时和别的列表一样
    expect(at(1440, { photo: true, detailOpen: false })).toEqual(at(1440, { detailOpen: false }));
  });
});

describe('公众号原版：像推文那样列表不动、详情吃掉剩下的，窗口变窄时先保住原版那么宽', () => {
  const page = (width: number, more: Partial<Parameters<typeof computeLayout>[0]> = {}) => at(width, { original: true, ...more });
  const bareMin = 456 + 98;
  const open = (width: number) => width - 8 - 272 - 8 - 8 - 8;

  it('窗口再宽，列表还是 648，详情吃掉剩下的（原版停在详情正中）', () => {
    // 防：照 12-03 的理解，详情就 680、多的全给列表，拉宽了详情不动（2026-12-16 用户验收第 20 张说的，第 22 张）
    expect(page(1800)).toEqual({ sidebar: 'open', mode: 'split', list: 648, detail: open(1800) - 648 });
    expect(page(1900).detail).toBeGreaterThan(page(1800).detail);
  });

  it('1440 宽（13 寸）：侧栏、列表、详情 680 正好放下，列表就是最窄的 456', () => {
    expect(page(1440)).toEqual({ sidebar: 'open', mode: 'split', list: 456, detail: 680 });
  });

  it('窗口变窄：先让掉详情多出来的，再缩列表（到 456）保住原版 680，再收起侧栏', () => {
    // 防：先缩原版、原版跟着重排；或者列表还宽着就先把侧栏收掉
    const roomy = 8 + 8 + 272 + 8 + 8 + 648 + 680;
    expect(page(roomy)).toEqual({ sidebar: 'open', mode: 'split', list: 648, detail: 680 });
    expect(page(roomy - 100)).toEqual({ sidebar: 'open', mode: 'split', list: 548, detail: 680 });
    expect(page(1500)).toMatchObject({ sidebar: 'open', detail: 680 });
    expect(page(1439)).toEqual({ sidebar: 'closed', mode: 'split', list: 648, detail: 1439 - 8 - 8 - 648 - 8 });
  });

  it('侧栏收起后又是列表先缩，最窄再宽出红绿灯和「显示侧栏」那一截（工具栏放得下），才缩原版（到 460），再窄一次只显示一栏', () => {
    // 防：侧栏收起后列表还缩到 456，左边让了红绿灯，搜索按钮顶出列表、压在详情上
    const narrow = 8 + 8 + bareMin + 8 + 680;
    expect(page(narrow)).toEqual({ sidebar: 'closed', mode: 'split', list: bareMin, detail: 680 });
    expect(page(narrow - 100)).toEqual({ sidebar: 'closed', mode: 'split', list: bareMin, detail: 580 });
    const edge = 8 + 8 + bareMin + 8 + 460;
    expect(page(edge)).toEqual({ sidebar: 'closed', mode: 'split', list: bareMin, detail: 460 });
    expect(page(edge - 1)).toEqual({ sidebar: 'closed', mode: 'overlay', list: null, detail: edge - 1 });
  });

  it('侧栏你收起了：一样列表 648、详情吃掉剩下的', () => {
    expect(page(1600, { sidebarWanted: false })).toEqual({ sidebar: 'closed', mode: 'split', list: 648, detail: 1600 - 8 - 8 - 648 - 8 });
  });

  it('别的来源拖过分隔线也不管：和没拖过一样', () => {
    // 防：在推文里拖宽的列表带到公众号，原版被压窄
    expect(page(1440, { listWanted: 800 })).toEqual(page(1440));
    expect(page(1800, { listWanted: 500 })).toEqual(page(1800));
  });

  it('拖过分隔线（2026-12-09 用户定能拖）：列表照拖出来的宽，窗口宽窄变的是详情；推文那边各记各的', () => {
    // 防：拖了不认，或者窗口一拉宽又弹回去
    const narrowed = { list: 500, detail: open(1800) - 500 };
    expect(page(1800, { pageWanted: narrowed })).toEqual({ sidebar: 'open', mode: 'split', list: 500, detail: open(1800) - 500 });
    expect(page(1900, { pageWanted: narrowed }).list).toBe(500);
    expect(page(1800, { pageWanted: { list: 500, detail: 996 }, listWanted: 600 })).toEqual(page(1800, { pageWanted: { list: 500, detail: 996 } }));
    expect(at(1800, { pageWanted: { list: 500, detail: 996 } })).toEqual(at(1800));
  });

  it('拖窄了原版（拖到 520）：拉宽窗口详情跟着宽，拉窄时先缩列表保住拖出来的 520，不弹回 680；收了侧栏再缩到 460', () => {
    // 防：拖窄的原版一拉窗口就弹回原版那么宽，或者先缩原版
    const dragged = { list: open(1800) - 520, detail: 520 };
    expect(page(1800, { pageWanted: dragged })).toMatchObject({ sidebar: 'open', list: dragged.list, detail: 520 });
    expect(page(1900, { pageWanted: dragged })).toMatchObject({ list: dragged.list, detail: 620 });
    expect(page(1400, { pageWanted: dragged })).toEqual({ sidebar: 'open', mode: 'split', list: open(1400) - 520, detail: 520 });
    const narrow = 8 + 8 + bareMin + 8 + 520;
    expect(page(narrow, { pageWanted: dragged })).toEqual({ sidebar: 'closed', mode: 'split', list: bareMin, detail: 520 });
    expect(page(narrow - 30, { pageWanted: dragged })).toEqual({ sidebar: 'closed', mode: 'split', list: bareMin, detail: 490 });
  });

  it('拖宽了列表又拉窄窗口：拖宽的那截先让掉，原版保住 680 才收侧栏', () => {
    // 防：拖宽一点就让侧栏早早收起，或者原版被挤窄
    const dragged = { list: 760, detail: open(1800) - 760 };
    expect(page(1800, { pageWanted: dragged })).toMatchObject({ list: 760, detail: open(1800) - 760 });
    expect(page(1500, { pageWanted: dragged })).toEqual({ sidebar: 'open', mode: 'split', list: open(1500) - 680, detail: 680 });
    expect(page(1440, { pageWanted: dragged })).toEqual(page(1440));
  });

  it('拖分隔线的范围：列表最窄 456（侧栏收着再宽出那一截），详情最窄 460', () => {
    // 防：拖到列表的工具栏放不下，或者原版窄到排不开
    expect(listMin(sizes, false, true)).toBe(456);
    expect(listMin(sizes, true, true)).toBe(bareMin);
    expect(listMin(sizes, false)).toBe(400);
  });

  it('铺满阅读、没开详情：和别的来源一样', () => {
    expect(page(1440, { full: true })).toEqual(at(1440, { full: true }));
    expect(page(1440, { detailOpen: false })).toEqual(at(1440, { detailOpen: false }));
  });
});

describe('GitHub：墙是主角，详情定宽、多出来的给墙', () => {
  const project = (width: number, more: Partial<Parameters<typeof computeLayout>[0]> = {}) => at(width, { project: true, ...more });
  const open = (width: number) => width - 8 - 272 - 8 - 8 - 8;

  it('窗口宽：详情就 552，多出来的都给墙，再宽详情也不动', () => {
    // 防：点开一个项目墙被挤成窄窄两列小图，右边详情两边空着一大片（2026-12-27 用户给的图）
    expect(project(1945)).toEqual({ sidebar: 'open', mode: 'split', list: open(1945) - 552, detail: 552 });
    expect(project(2560)).toEqual({ sidebar: 'open', mode: 'split', list: open(2560) - 552, detail: 552 });
    expect(project(1945, { sidebarWanted: false })).toEqual({ sidebar: 'closed', mode: 'split', list: 1945 - 8 - 8 - 8 - 552, detail: 552 });
  });

  it('窗口变窄：先缩墙到 648，再缩详情到 460；收侧栏、一次只剩一栏都和推文在同一个地方', () => {
    // 防：窗口窄时墙比推文的列表还窄，或者侧栏早早收起
    const roomy = 8 + 8 + 272 + 8 + 8 + 648 + 552;
    expect(project(roomy + 100)).toMatchObject({ sidebar: 'open', list: 748, detail: 552 });
    expect(project(roomy)).toMatchObject({ sidebar: 'open', list: 648, detail: 552 });
    expect(project(1440)).toEqual(at(1440));
    expect(project(1412)).toEqual({ sidebar: 'open', mode: 'split', list: 648, detail: 460 });
    for (const width of [1412, 1411, 1132, 1131, 520]) {
      const { sidebar, mode } = at(width);
      expect(project(width)).toMatchObject({ sidebar, mode });
    }
  });

  it('侧栏自己收了：宽出来的那截也给墙，再窄又是先缩墙、再缩详情', () => {
    // 防：侧栏一收，详情突然变宽、墙还是 648
    expect(project(1411)).toEqual({ sidebar: 'closed', mode: 'split', list: 1411 - 8 - 8 - 8 - 552, detail: 552 });
    expect(project(1200)).toEqual({ sidebar: 'closed', mode: 'split', list: 648, detail: 1200 - 8 - 8 - 8 - 648 });
  });

  it('拖过分隔线：保住拖出来的详情多宽，窗口宽窄变的是墙；和推文、公众号各记各的', () => {
    // 防：在 GitHub 拖宽了墙，回到推文列表也跟着变宽；或者一拉窗口详情又弹回去
    const dragged = { list: open(1900) - 700, detail: 700 };
    expect(project(1900, { projectWanted: dragged })).toMatchObject({ list: dragged.list, detail: 700 });
    expect(project(2100, { projectWanted: dragged })).toMatchObject({ list: open(2100) - 700, detail: 700 });
    expect(project(1440, { projectWanted: dragged })).toMatchObject({ sidebar: 'open', list: 648, detail: open(1440) - 648 });
    expect(project(1900, { listWanted: 500, pageWanted: { list: 500, detail: 900 } })).toEqual(project(1900));
    expect(at(1900, { projectWanted: dragged })).toEqual(at(1900));
  });

  it('墙拖得比 648 还窄：照拖的，窗口变窄时缩的是详情；侧栏收着时墙留得下工具栏', () => {
    // 防：拖窄的墙自己弹回 648
    const dragged = { list: 500, detail: open(1600) - 500 };
    expect(project(1600, { projectWanted: dragged })).toMatchObject({ list: 500, detail: dragged.detail });
    expect(project(1440, { projectWanted: dragged })).toMatchObject({ list: 500, detail: open(1440) - 500 });
    expect(project(1200, { projectWanted: { list: 420, detail: 900 }, sidebarWanted: false }).list).toBe(400 + 98);
  });

  it('铺满阅读、没开详情：和别的来源一样', () => {
    expect(project(1900, { full: true })).toEqual(at(1900, { full: true }));
    expect(project(1900, { detailOpen: false })).toEqual(at(1900, { detailOpen: false }));
  });

  it('看着报告：没开哪条，放得下两栏时右边也占着；放不下就一栏，不收侧栏（防：报告挤成一条，或者右边空一大块）', () => {
    const report = (width: number, more: Parameters<typeof at>[1] = {}) => at(width, { beside: true, detailOpen: false, ...more });
    expect(report(1440)).toEqual(at(1440));
    expect(report(900)).toEqual({ sidebar: 'open', mode: 'none', list: null, detail: 0 });
    expect(report(900, { detailOpen: true }).mode).toBe('overlay');
    // 铺满的是开着的那条：关了它，报告照旧两栏
    expect(report(1440, { full: true }).mode).toBe('split');
    expect(report(1440, { full: true, detailOpen: true }).mode).toBe('full');
  });
});

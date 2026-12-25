// 眼前的列表是哪个来源的、侧栏和 ⌘K 要的各来源几条（从 App.tsx 拆出来，第 1 段第 31 张工单）。
// 接上数据的（来源名单里 live 的：X、公众号）照常列；别的来源（Reddit、网页……）的页面写好了但藏着，
// 外框说能看（检查里的假外框，Shell.preview）才露出来（docs/adr/0007）。
// 藏着的来源后台就算给了条数也不算收过，侧栏、⌘K、搜索面板都不列它；网址、⌘K 也去不了（回到第一个来源）。
import type { Tallies } from '../../bridge';
import type { Page } from '../../nav';
import { ALL_SOURCES, shownSource, SOURCES, sourceById, type Source } from '../../sources';

export interface SourceCounts {
  /** 收过东西的来源（全扔进废纸篓了也算：废纸篓在它下面） */
  collected: ReadonlySet<string>;
  /** 各来源一共几条（侧栏来源右边、「全部」右边的数字；未读几条在列表上面「未读」后面，待定第 151 张） */
  totals: ReadonlyMap<string, number>;
  trashed: ReadonlyMap<string, number>;
  /** 各来源归档的几个（只有 GitHub 的能归档） */
  archived: ReadonlyMap<string, number>;
  /** 各来源尚未归类几条（侧栏「尚未归类」右边的数字，待定第 31 张） */
  unsorted: ReadonlyMap<string, number>;
  /** 眼前这个来源里各分类几条（侧栏分类旁的数字、⌘K） */
  categories: ReadonlyMap<number, number>;
}

/** 列表是哪个来源的：这一页的；设置里是进设置之前那一页的；藏着的、认不得的回到第一个来源。全部来源一起搜的结果页是 ALL_SOURCES（搜索第 08 张） */
export function listSource(page: Page, backTo: Page | null, preview: boolean): Source {
  if (page.source === ALL_SOURCES.id) return ALL_SOURCES;
  for (const id of [page.source, backTo?.source]) {
    const source = id === undefined ? undefined : sourceById(id);
    if (source && shownSource(source, preview)) return source;
  }
  return SOURCES[0];
}

/** listed：眼前这张列表一共几条（刚收进第一条、条数还没问回来时，眼前的列表有了也算收过） */
export function sourceCounts(tallies: Tallies | null, at: { source: string; listed: number; preview: boolean }): SourceCounts {
  const shown = (id: string) => {
    const source = sourceById(id);
    return source !== undefined && shownSource(source, at.preview);
  };
  const rows = (tallies?.sources ?? []).filter((one) => shown(one.source));
  return {
    collected: new Set([
      ...rows.filter((one) => one.total + one.trashed + one.archived > 0).map((one) => one.source),
      ...(at.listed > 0 && shown(at.source) ? [at.source] : []),
    ]),
    totals: new Map(rows.map((one) => [one.source, one.total])),
    trashed: new Map(rows.map((one) => [one.source, one.trashed])),
    archived: new Map(rows.map((one) => [one.source, one.archived])),
    unsorted: new Map(rows.map((one) => [one.source, one.unsorted])),
    categories: new Map((tallies?.categories ?? []).filter((one) => one.source === at.source).map((one) => [one.category, one.count])),
  };
}

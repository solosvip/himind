// 到一条收藏所在的来源、打开它：⌘K 里搜到的（commandWiring）、任务角里点的（TaskFoot）、插件提示里「在 himind 里看」（useWindowCommands）、
// 拖进来的文件收完跳过去（drop，电脑上的文件第 01 张）。
// 先说好「到了那一页、数据到了就开这一条」（useBrowse 的 reach），再去那一页（从设置、别的来源过去都一样，算重新进这一页）
import { pageKey, type Page } from './history';
import { navGo } from './navStore';

export function reachItem(reach: (page: string, id: number) => void, source: string, id: number) {
  const page: Page = { source, path: [] };
  reach(pageKey(page), id);
  navGo(page, { root: true });
}

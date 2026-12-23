// 去知识库看一条（第 34 张工单）：行上「已进知识库 · 查看条目」、菜单「查看知识库条目」、详情的知识库一行、提示条「查看」、⌘K 都走这里。
// 到知识库全部条目那一页、开着这一条（先说开着它，那一页就不再自动开第一条）；从内容里点过去的，工具栏有「‹」回来。
import { kbPage, navGo, navOpen } from '../../nav';

export function goEntry(id: number, { root = false }: { root?: boolean } = {}) {
  navGo(kbPage(), { root });
  navOpen(id);
}

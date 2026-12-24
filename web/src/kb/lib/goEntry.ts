// 去知识库看一条：行上的菜单、详情的知识库一行、提示条「查看」都走这里。
// 条目页随知识库的下一步做（.scratch/知识库/issues/04），这之前先到知识库。
import { kbPage, navGo } from '../../nav';

export function goEntry(_id: number) {
  navGo(kbPage());
}

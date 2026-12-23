// 知识库的一页列哪些条目（第 34 张工单，新原型 知识库.js 的 list）：全部条目、一个分类、一种条目类型；新收的在前，同一天的照后台的先后（刚入库的在最上面）。
// 条目类型各配一个图标，侧栏、列表、详情都用它。
import type { IconName } from '../../icons';
import type { Kb, KbEntry } from '../../bridge';
import { CATEGORY, KB_TYPE, type Page } from '../../nav';

const TYPE_ICON: Record<string, IconName> = { 深度参考: 'doc', 产品档案: 'cloud', 概念档案: 'spark', 'GitHub 项目档案': 'folder' };

/** 条目类型的图标；认不得的类型用文档 */
export const typeIcon = (type: string): IconName => TYPE_ICON[type] ?? 'doc';

/** 这一页列的条目 */
export function entriesOf(kb: Kb | null, page: Page): KbEntry[] {
  const all = kb?.entries ?? [];
  const [kind, name] = page.path;
  const kept = kind === CATEGORY ? all.filter((one) => one.dir === name) : kind === KB_TYPE ? all.filter((one) => one.type === name) : all;
  // sort 是稳的：同一天收的照后台给的先后
  return [...kept].sort((a, b) => b.addedOn.localeCompare(a.addedOn));
}

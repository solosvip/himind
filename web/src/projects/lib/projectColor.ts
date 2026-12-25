// 一个项目的星图用什么颜色：照它放在哪个分类。GitHub 自己那十二个分类（后台 StarterCategories.swift 先建好的）各有一种颜色，和 HiGitHub 一样；
// 用户自己建的、改过名的照编号从里面取一种，改名、挪先后都不变；子分类跟着上一层；没归类的是灰的。
import type { ShownCategory } from '../../categories';

const OWN: Record<string, string> = {
  'AI 与智能工具': '#7C3AED', // 样式例外：画进星图里的，是图片内容
  开发与编程: '#2563EB', // 样式例外：画进星图里的，是图片内容
  设计与创作: '#DB2777', // 样式例外：画进星图里的，是图片内容
  内容与媒体: '#C2410C', // 样式例外：画进星图里的，是图片内容
  数据与分析: '#0E7490', // 样式例外：画进星图里的，是图片内容
  自动化与效率: '#047857', // 样式例外：画进星图里的，是图片内容
  运维与部署: '#475569', // 样式例外：画进星图里的，是图片内容
  安全与隐私: '#DC2626', // 样式例外：画进星图里的，是图片内容
  学习与资源: '#B45309', // 样式例外：画进星图里的，是图片内容
  SKILL: '#4F46E5', // 样式例外：画进星图里的，是图片内容
  提示词: '#0F766E', // 样式例外：画进星图里的，是图片内容
};
export const COLORS = Object.values(OWN);
/** 没归类的、放在「其他」里的 */
const GREY = '#6B7280'; // 样式例外：同上

export function projectColor(category: Pick<ShownCategory, 'id' | 'parent' | 'path'> | undefined): string {
  if (!category) return GREY;
  const top = category.path.split(' › ')[0]!;
  if (top === '其他') return GREY;
  return OWN[top] ?? COLORS[(category.parent ?? category.id) % COLORS.length]!;
}

// 一个分类那一页空着时（新原型 范围栏.js 的 catEmpty）：这个来源在这个分类里一条都没有，说怎么放进来；
// 别的来源里有的，以后（第 2 段有了别的来源）在下面列出来、点一下切过去。分类已经删掉了（从「‹」退回来的），说一句它没了。
// 只管「全部」：切到未读、星标时照列表自己的说法。新建的分类等着问「要不要找一找」时，那一块放在说明下面（find）。
import type { ReactNode } from 'react';
import type { Category } from '../../bridge';
import { categoryIcon } from '../../categories';
import { EmptyState } from '../../parts';
import { sourceById } from '../../sources';

interface CategoryEmptyProps {
  category: Category | 'none' | undefined;
  pathOf(one: Category): string;
  source: string;
  find?(id: number, where: 'page'): ReactNode;
}

export function CategoryEmpty({ category, pathOf, source, find }: CategoryEmptyProps) {
  // 尚未归类那一页（待定第 31 张）：处理完了
  if (category === 'none') return <EmptyState icon="inbox" title="已全部归类" note="新收藏的内容在归类前显示在此处。" />;
  if (!category) return <EmptyState icon="tag" title="此分类不存在" note="此分类已被删除，其中的内容均已保留。" />;
  const name = sourceById(source)?.name ?? '';
  return (
    <EmptyState icon={categoryIcon(category)} title={`${name} 中尚无「${pathOf(category)}」`} note="将内容拖到左侧的此分类上，或选中后按 T 放进此分类。">
      {find?.(category.id, 'page')}
    </EmptyState>
  );
}

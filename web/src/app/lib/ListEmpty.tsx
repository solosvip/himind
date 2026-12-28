// 列表空着时写什么：搜索没搜到、废纸篓、归档空着、一个分类里没有；别的（一条都没收过、筛选里没有）列表自己说，这里回 undefined。
import type { ReactNode } from 'react';
import type { Binned, Category, SemanticLooked } from '../../bridge';
import { EmptyState } from '../../parts';
import { CategoryEmpty } from './CategoryEmpty';

interface Where {
  /** 搜索结果页的条件：搜的字、是不是按含义搜 */
  search: { q?: string; what?: unknown } | null;
  /** 按含义搜，一条够得上的都没有：查过几条 */
  looked?: SemanticLooked | undefined;
  trash: Binned;
  /** 在哪个分类那一页；undefined 是不在，'none' 是尚未归类，'gone' 是这个分类已经删了 */
  category: Category | 'none' | 'gone' | undefined;
  /** 分类写给人看的名字（子分类连着上一层写） */
  pathOf(category: Category): string;
  /** 一个分类那一页空着时，空状态下面那一块「要不要找一找」（给分类的编号和 'page'，画出来那一块；没有要问的是 null） */
  find?(id: number, where: 'page'): ReactNode;
  /** 列表的是哪个来源，它的东西叫什么（推文、文章……） */
  source: string;
  word: string;
}

/** 已搜索 640 条内容，另有 46 条没有文字或尚未处理。 */
const lookedNote = ({ items, left }: SemanticLooked) => `已搜索 ${items} 条内容${left ? `，另有 ${left} 条没有文字或尚未处理` : ''}。`;

export function listEmpty({ search, looked, trash, category, pathOf, find, source, word }: Where): ReactNode {
  if (search) {
    const { q, what } = search;
    return (
      <EmptyState
        icon="search"
        title={q ? `没有${what ? `与「${q}」含义相近` : `包含「${q}」`}的${word}` : `没有符合条件的${word}`}
        note={q ? (what ? `${looked ? lookedNote(looked) : ''}请更换说法，或减少搜索条件。` : '请更换关键词，或搜索作者的拼音首字母。') : '请减少搜索条件。'}
      />
    );
  }
  if (trash === 'archived') return <EmptyState icon="archive" title="尚无归档的项目" note="在 GitHub 上取消星标的项目会自动归档。" />;
  if (trash) return <EmptyState icon="trash" title="废纸篓为空" note="移到废纸篓的内容保留在此处，不会自动清空，可随时放回。" />;
  if (category === undefined) return undefined;
  return <CategoryEmpty category={category === 'gone' ? undefined : category} pathOf={pathOf} source={source} find={find} />;
}

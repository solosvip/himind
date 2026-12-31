// 这几页要的：外壳给的，和一行要用的。
import type { Category, EditRow, Item } from '../../bridge';
import type { ItemListProps } from '../../item-list';
import type { EditFeed } from './editFeed';

export interface EditPageProps extends Pick<ItemListProps, 'actions' | 'width' | 'place'> {
  feed: EditFeed;
  /** 全部分类：现在叫什么、图标、能挑哪几个 */
  categories: readonly Category[];
  /** 右边开着哪条 */
  opened: number | null;
  onOpen(item: Item): void;
  /** 去看改的是知识库哪一页、哪条提示词 */
  onSpot(row: EditRow): void;
  /** 给每日检查选模型 */
  onModel(at: HTMLElement): void;
  onMenu(item: Item, at: { x: number; y: number }, ring: HTMLElement | undefined): void;
}

/** 一行：哪一处、哪条收藏、开着没有、点了打开它 */
export interface RowProps {
  feed: EditFeed;
  row: EditRow;
  item: Item;
  selected: boolean;
  onOpen(item: Item): void;
}

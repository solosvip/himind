// 图墙里一张图的右上角（所有图墙和图片墙共用，样子在 wallCard.css；界面整理第 06 张）：
// 标过星的一颗小金星；指到这一张换成标星、放进分类、更多（和一行一条的列表同一组，废纸篓里的是放回、彻底删除）。
import type { Item } from '../../bridge';
import { Icon } from '../../icons';
import { RowButton } from '../../parts';
import { only, RowButtons, type RowActions } from './RowButtons';

export function CardCorner({ item, actions }: { item: Item; actions: RowActions }) {
  return (
    <>
      {item.starred && (
        <span className="card-tag card-star">
          <Icon name="starFill" size="sm" />
        </span>
      )}
      <span className="card-acts">
        <RowButtons item={item} actions={actions} />
        <RowButton icon="more" iconSize="md" label="更多" onClick={only((button) => actions.more(item, button))} />
      </span>
    </>
  );
}

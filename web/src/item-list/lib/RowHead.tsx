// 列表里一条最上面那一行（推文、文章、文件、一起搜的结果共用，界面整理第 02、05 张）：谁和什么时候，13 灰，永远一行。
// 左边名字（点了去作者页），后面可以接一小段：Reddit 的版块、一起搜的结果是哪个来源的；右边标过星的金星、分类（第一个，多的写 +N）、时间。
// 鼠标指到这一条（或者用键盘挪到按钮上），右边换成标星、放进分类、「更多」；存到知识库、复制路径、打开原文在「更多」和右键里，快捷键照旧。
// 废纸篓里的换成「放回」「彻底删除」。按钮平时是透明的、不是拿掉：用快捷键开分类小面板时还贴着它的位置。
import type { MouseEventHandler, ReactNode } from 'react';
import type { Item } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { RowButton, StatusDot } from '../../parts';
import { agoText } from '../../shared';
import { only, RowButtons, type RowActions } from './RowButtons';

export interface RowHeadProps {
  item: Item;
  now: Date;
  actions: RowActions;
  /** 放在哪几个分类里 */
  categories: readonly ShownCategory[];
  /** 写哪个时候：推文是发的时候，文章、文件是收藏的时候 */
  at: Date;
  /** 名字 */
  children: ReactNode;
  /** 鼠标停在名字上写什么 */
  hint?: string;
  /** 点名字去作者页；不知道是谁的不给 */
  toAuthor?: MouseEventHandler<HTMLElement>;
  /** 名字后面接着的一小段 */
  after?: ReactNode;
  /** 正在忙什么：占着分类的位置写 */
  busy?: string;
}

export function RowHead({ item, now, actions, categories, at, children, hint, toAuthor, after, busy }: RowHeadProps) {
  const [category] = categories;
  return (
    <div className="item-row-head">
      <span className="item-row-who">
        <span className="item-row-name" title={hint} data-author-link={toAuthor ? '' : undefined} onClick={toAuthor}>
          {children}
        </span>
        {after && <span className="item-row-after">{after}</span>}
      </span>
      <span className="item-row-facts">
        {item.starred && <Icon name="starFill" size="sm" className="item-row-star" />}
        {busy ? (
          <span className="item-row-busy">
            <StatusDot state="running" />
            <span>{busy}</span>
          </span>
        ) : (
          category && (
            <span className="item-row-cat" title={categories.map((one) => one.name).join('、')}>
              <span>{category.name}</span>
              {categories.length > 1 && ` +${categories.length - 1}`}
            </span>
          )
        )}
        <time className="item-row-time" dateTime={at.toISOString()}>
          {agoText(at, now)}
        </time>
      </span>
      <span className="item-row-acts">
        <RowButtons item={item} actions={actions} />
        <RowButton className="item-row-menu" icon="more" iconSize="md" label="更多" onClick={only((button) => actions.more(item, button))} />
      </span>
    </div>
  );
}

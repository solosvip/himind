// 一行上、一张图的右上角常用的那两颗按钮（所有来源共用）：标星、放进分类（在哪个分类里时是强调色；第 12、13 张工单），
// 别的在「更多」里；废纸篓里的是「放回」「彻底删除」（第 15 张工单）。按这些按钮不打开这一条。
import type { MouseEvent } from 'react';
import type { DetailVideo, Item } from '../../bridge';
import { RowButton } from '../../parts';
import { useKeyText } from '../../shortcuts';

/** 一行上的按钮点了做什么（列表交给外壳） */
export interface RowActions {
  star(item: Item): void;
  /** 放进分类：在这颗按钮下面开选分类的小面板 */
  file(item: Item, button: HTMLElement): void;
  /** 「更多」：在这颗按钮下面开菜单 */
  more(item: Item, button: HTMLElement): void;
  /** 点了头像、名字：去作者页 */
  author(item: Item): void;
  /** 列表里原地放视频（待定第 26 张）：要这一条配图第几格的视频；后台没开（提示条说一声）、没有能放的地址（打开原帖）是 null */
  video(item: Item, tile: number): Promise<DetailVideo | null>;
  /** 废纸篓里的：放回、彻底删除（先确认） */
  restore(item: Item): void;
  purge(item: Item): void;
}

/** 行里的按钮：点了只做它自己的事，不算点了这一行 */
export const only = (run: (button: HTMLElement) => void) => (event: MouseEvent<HTMLElement>) => {
  event.stopPropagation();
  run(event.currentTarget);
};

/** 拿回墙上那颗按钮叫什么：归档的是恢复，废纸篓里的是放回 */
export const backLabel = (...items: readonly Item[]) => (items.every((item) => item.archived) ? '恢复' : '放回');

export function RowButtons({ item, actions }: { item: Item; actions: RowActions }) {
  const key = useKeyText();
  return item.trashed ? (
    <>
      <RowButton icon="undo" iconSize="md" label={backLabel(item)} data-act="restore" onClick={only(() => actions.restore(item))} />
      <RowButton icon="trash" iconSize="md" label="彻底删除" shortcut={key('trash')} data-act="purge" onClick={only(() => actions.purge(item))} />
    </>
  ) : (
    <>
      <RowButton
        icon={item.starred ? 'starFill' : 'star'}
        iconSize="md"
        tone="star"
        pressed={item.starred}
        label={item.starred ? '取消标星' : '标星'}
        shortcut={key('star')}
        data-act="star"
        onClick={only(() => actions.star(item))}
      />
      <RowButton icon="tag" iconSize="md" pressed={item.categories.length > 0} label="放进分类" shortcut={key('file')} data-act="cat" onClick={only((button) => actions.file(item, button))} />
    </>
  );
}

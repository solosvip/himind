// 小窗里勾哪几个方向：后台先给默认的，快速决策想好了再给一回；用户点过的那几个照用户的，晚到的建议不去动它。只有计算。
import type { IconName } from '../../icons';

/** 小窗里列的一个方向（图标是网页里有的那个名字） */
export interface SaveDirection {
  id: string;
  /** 勾选那一行怎么叫它 */
  name: string;
  /** 名字后面跟的一句：勾上会怎样。名字说得清的没有 */
  note: string | null;
  /** 进度里它拆出来的东西怎么叫 */
  thing: string;
  icon: IconName;
  on: boolean;
  /** 适用什么内容：悬停在这一行上时说 */
  when: string;
}

export interface Choice {
  suggested: ReadonlySet<string>;
  /** 用户点过的：号 → 勾没勾 */
  mine: ReadonlyMap<string, boolean>;
}

export const emptyChoice: Choice = { suggested: new Set(), mine: new Map() };

export const isChecked = (choice: Choice, id: string) => choice.mine.get(id) ?? choice.suggested.has(id);

export const suggest = (choice: Choice, ids: readonly string[]): Choice => ({ ...choice, suggested: new Set(ids) });

export const toggle = (choice: Choice, id: string, next: boolean): Choice => ({ ...choice, mine: new Map(choice.mine).set(id, next) });

/** 开始时发哪几个：开着的里面勾着的，照列表的先后 */
export const picked = (choice: Choice, directions: readonly SaveDirection[]) =>
  directions.filter((one) => one.on && isChecked(choice, one.id)).map((one) => one.id);

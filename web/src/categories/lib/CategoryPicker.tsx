// 放进分类（T、行上和详情工具栏的标签按钮、菜单的「放进分类」；新原型 行为.js 的 catPicker）：勾几个的小面板（parts 的 CheckPicker），
// 一个分类一行，带图标和这个来源里几条；子分类照侧栏往里缩一格，打着字筛的时候连着上一层写。
import type { Category } from '../../bridge';
import { CheckPicker } from '../../parts';
import { categoryIcon } from './categoryIcons';
import { categoryPath, withChildren } from './tree';

export interface PickerProps {
  categories: readonly Category[];
  /** 这个来源里各分类几条 */
  counts: ReadonlyMap<number, number>;
  /** 要放的那几条现在各在哪些分类里 */
  targets: readonly { id: number; categories: readonly number[] }[];
  /** 这几条都放进（add）、都移出这个分类；没成回 false */
  onToggle(category: Category, add: boolean): Promise<boolean>;
  /** 新建这个名字的分类并把这几条放进去；没建成回 null */
  onCreate(name: string): Promise<Category | null>;
}

export function CategoryPicker({ categories, counts, targets, onToggle, onCreate }: PickerProps) {
  // 这个来源里几条：打开时的数，加上这几条在面板里挪进挪出的；上一层连子分类里的一起算，两处都在的只算一条
  const count = (one: Category, all: readonly Category[], start: readonly (readonly number[])[], now: readonly (readonly number[])[]) => {
    const family = withChildren(one.id, all);
    const held = (where: readonly (readonly number[])[]) => where.filter((ids) => family.some((id) => ids.includes(id))).length;
    return Math.max(0, (counts.get(one.id) ?? 0) + held(now) - held(start));
  };
  return (
    <CheckPicker<Category>
      all={categories}
      targets={targets.map((target) => ({ id: target.id, chosen: target.categories }))}
      words={{
        search: '搜索或新建分类',
        list: '分类',
        create: (name) => `新建分类「${name}」`,
        none: '尚无分类，输入名称即可新建',
        foot: '勾选立即生效，可放进多个分类',
      }}
      look={{ icon: categoryIcon, path: categoryPath, sub: (one) => one.parent !== null, count, clashes: (one) => one.parent === null }}
      onToggle={onToggle}
      onCreate={onCreate}
    />
  );
}

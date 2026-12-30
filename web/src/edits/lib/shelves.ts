// 一处改动说到的分类现在叫什么、在哪个分类下面、用哪个图标：还在的照现在的（后来改过名的写新名字），没了的照那时候的。order 是它在侧栏里排第几。
import type { Category, EditPlace } from '../../bridge';
import { categoryIcon } from '../../categories';
import type { IconName } from '../../icons';

export interface Shelves {
  look(place: EditPlace): { name: string; up: string | null; icon: IconName };
  order(place: EditPlace): number;
}

export function shelvesOf(all: readonly Category[]): Shelves {
  const byId = new Map(all.map((one, at) => [one.id, { one, at }]));
  const found = ({ id }: EditPlace) => (id === null ? undefined : byId.get(id));
  return {
    look(place) {
      const one = found(place)?.one;
      if (!one) return { name: place.name, up: place.up, icon: categoryIcon({ name: place.name, icon: null }) };
      return { name: one.name, up: one.parent === null ? null : (byId.get(one.parent)?.one.name ?? null), icon: categoryIcon(one) };
    },
    order: (place) => found(place)?.at ?? all.length,
  };
}

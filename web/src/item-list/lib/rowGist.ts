// 一条推文在列表里露哪几句（tweet 的 gist.ts）：画那一行、估行高、看搜到的词露没露都要，同一条只读一回。
import type { Item } from '../../bridge';
import { gist, type Gist } from '../../tweet';

const read = new WeakMap<Item, Gist>();

export function gistOf(item: Item): Gist {
  const had = read.get(item);
  if (had) return had;
  const found = gist(item.lead);
  read.set(item, found);
  return found;
}

// 条目页的上一条、下一条：列表上正只看标星的、只看一类、找着字，就只在挑出来的那些里换。
import type { Direction, Entry, WindowShell } from '../../bridge';
import { neighbours } from '../../knowledge';
import { filterOf } from './filter';
import { sift } from './sift';

export function besideOf(shell: WindowShell, entry: Entry, direction: Direction | undefined) {
  const filter = filterOf(entry.direction.id);
  return neighbours(shell, entry.direction.id, entry.id, (row) => !direction || sift([row], direction.use, filter).length > 0);
}

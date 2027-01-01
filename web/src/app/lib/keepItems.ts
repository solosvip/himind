// 「存到知识库」（详情最底下那一行、右键、L、多选、拖到侧栏、⌘K 都是它）：叫开底下的框，和助手一起整理这几条。最近删除里的不算。
import { openKeep } from '../../assistant';
import type { Item } from '../../bridge';

export function keepItems(items: readonly Pick<Item, 'id' | 'trashed'>[]) {
  const ids = items.filter((item) => !item.trashed).map((item) => item.id);
  if (ids.length) openKeep(ids);
}

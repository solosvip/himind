// 进知识库（第 34 张工单，新原型 行为.js 的 ingest）：进过的不再进一遍——就一条且进过的直接去看它的知识库条目，
// 几条里有进过的只处理没进过的（逐条处理，intake 模块）；都进过了说一声。废纸篓里的不进。
import type { Item } from '../../bridge';
import { startIntake } from '../../intake';
import { goEntry } from '../../kb';
import { showToast } from '../../parts';

export function toKb(items: readonly Item[]) {
  const fresh = items.filter((item) => item.kb === undefined && !item.trashed);
  const [one] = items;
  if (fresh.length) startIntake(fresh);
  else if (items.length === 1 && one?.kb !== undefined) goEntry(one.kb);
  else if (items.length) showToast(`这 ${items.length} 条收藏均已在知识库中`, { icon: 'book' });
}

// 点「已不用」时那一问（备份整理第 02 张照用户点过头的小样，第 11 张照 12-16 发给用户的小样）：先问过后台另一台多存了哪几条，照回话写。
// 有多存的：几条单独排在要点块里，下面一条一行列前几条（来源写在右边），确认就是一起并入这台；没有的和以前一样；读不到它的备份的说为什么，
// 仍然标为不再使用的话那几条不并入（不然清理一直停着），焦点停在「取消」上。
import type { MacExtra, Result } from '../../bridge';
import type { ConfirmOptions } from '../../parts';
import { sourceById } from '../../sources';

export const quoted = (names: readonly string[]) => names.map((one) => `「${one}」`).join('');

/** 问一句的样子；merge：确认时要不要带上并入 */
export function retireQuestion(name: string, places: readonly string[], extra: Result<MacExtra>): { options: ConfirmOptions; merge: boolean } {
  const later = `以后${quoted(places)}只按这台的收藏清理。`;
  if (!extra.ok) {
    return {
      options: {
        title: `无法读取「${name}」的备份`,
        detail: [`${extra.message.replace(/。$/, '')}。连接后再点「已不用」。`, '如仍标为不再使用，仅在该 Mac 中的收藏不会并入。'],
        confirmLabel: '仍然标为不再使用',
        tone: 'choice',
        // 默认答案是「不」：↩ 不该把那几条丢下
        initial: 'no',
      },
      merge: false,
    };
  }
  const { count, items } = extra.value;
  if (!count) return { options: { title: `「${name}」已不再使用？`, detail: later, confirmLabel: '已不再使用', tone: 'choice' }, merge: false };
  return {
    options: {
      title: `「${name}」已不再使用？`,
      facts: [[`仅在「${name}」中的收藏`, `${count} 条`]],
      list: items.map((one) => [one.title.replace(/\s+/g, ' ').trim() || '（无标题）', sourceById(one.source)?.name ?? one.source] as const),
      more: count > items.length ? `还有 ${count - items.length} 条` : '',
      detail: ['连同图片和视频并入这台 Mac，保留分类、星标和已读状态。', later],
      confirmLabel: '并入这台 Mac',
      tone: 'choice',
    },
    merge: true,
  };
}

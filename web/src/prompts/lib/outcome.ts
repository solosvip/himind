// 整理完说什么：一条的说整理出几条、没有是为什么、没成是为什么；几条一起的合成一句。
import type { Gathering } from '../../bridge';
import type { IconName } from '../../icons';
import { countText } from '../../shared';

export interface Said {
  text: string;
  icon: IconName;
}

const NONE = '未找到可直接复制的提示词';
/** 原因接在冒号后面、分号前面，自己带的句号不要 */
const why = (reason: string | null | undefined) => (reason ? `：${reason.replace(/[。.；;]+$/, '')}` : '');

/** 全都有了结果的这一批（至少一条） */
export function outcome(results: readonly Gathering[]): Said {
  const failed = results.filter((one) => one.phase === 'failed');
  const sum = (key: 'made' | 'missed') => results.reduce((total, one) => total + one[key], 0);
  const made = sum('made'), missed = sum('missed'), many = results.length > 1;
  if (failed.length === results.length) {
    return { text: `${many ? `${countText(results.length, ' ')} 条收藏的` : ''}提示词整理失败${why(failed[0]?.problem)}`, icon: 'alert' };
  }
  const from = `${countText(results.length, ' ')} 条收藏中`;
  const parts = [
    made ? `已${many ? `从 ${from}` : ''}整理出 ${countText(made, ' ')} 条提示词` : `${many ? from : ''}${NONE}${many ? '' : why(results[0]?.none)}`,
    ...(missed ? [`另有 ${countText(missed, ' ')} 条与原文不一致，未保存`] : []),
    ...(failed.length ? [`${countText(failed.length, ' ')} 条收藏整理失败${why(failed[0]?.problem)}`] : []),
  ];
  return { text: parts.join('；'), icon: failed.length ? 'alert' : made ? 'check' : 'info' };
}

/** 停在那儿等的：原因里写明了会自己再来 */
export const heldText = (problem: string): string => `提示词尚未整理完成${why(problem)}`;

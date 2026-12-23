// 整理备份里写的字（DESIGN.md「十五、界面文字」，术语照 CONTEXT.md「备份」「媒体文件」两节）：分类、决定叫什么，一条的说明、页脚、
// 备份页那一行怎么写。照用户点过头的小样（备份整理第 04 张）。
import type { TidyCounts } from '../../bridge';
import type { IconName } from '../../icons';
import { dateText, sizeText } from '../../shared';
import { sourceById } from '../../sources';
import { missing, type Choice, type Difference, type Kind, type Part, type Plan, type Skipped, type Sum } from './model';

export const KIND_NAME: Record<Kind, string> = { only: '仅在备份', broken: '本机异常', local: '仅在本机', updated: '本机已更新' };

export const KIND_NOTE: Record<Kind, string> = {
  only: '已在 himind 中删除，备份中仍保留。未处理的内容会一直保留在备份中。',
  broken: '文件丢失或损坏，并非在 himind 中删除，建议从备份恢复。',
  local: '尚未备份，下次备份时自动存入，无需处理。',
  updated: '备份之后有更改，下次备份时自动更新，无需处理。',
};

export const KIND_EMPTY: Record<Kind, string> = {
  only: '没有仅在备份中的内容',
  broken: '本机文件均正常',
  local: '本机内容均已备份',
  updated: '没有待更新的内容',
};

export const CHOICE_NAME: Record<Kind, Partial<Record<Choice, string>>> = {
  only: { restore: '恢复到本机', keep: '只留在备份', delete: '从备份删除' },
  broken: { restore: '从备份恢复' },
  local: {},
  updated: {},
};

/** 确认那一步按怎么处理分开看：选项上写的（取消的是这一回改回没决定的） */
export const SHOWN_NAME: Record<Choice | 'cancel', string> = { delete: '删除', restore: '恢复', keep: '只留在备份', cancel: '取消处理' };

/** 上回恢复没成、这回还没动过的那一条右边写的 */
export const FAILED_NAME = '未能恢复';

export const CHOICE_ICON: Record<Choice, IconName> = { restore: 'download', keep: 'cloud', delete: 'trash' };

export const PART_NAME: Record<Part, string> = { whole: '整条收藏', image: '图片', video: '视频', file: '文件' };

/** 「图片 8 张 · 视频 1 个 · 文件 1 个」；整条收藏的前面写「整条收藏」 */
export function contentsText(one: Difference): string {
  return [one.whole && '整条收藏', one.images && `图片 ${one.images} 张`, one.videos && `视频 ${one.videos} 个`, one.files && `文件 ${one.files} 个`]
    .filter(Boolean)
    .join(' · ');
}

const WHEN: Record<Kind, string> = { only: '从本机删除', broken: '发现', local: '保存', updated: '更改' };

/** 备份位置：编号 → 名字 */
export type PlaceNames = ReadonlyMap<string, string>;

/** 在哪几个备份位置里：只有一个备份位置时不写；备份里也没有的本机异常另写（见 problemText） */
function placesText(one: Difference, names: PlaceNames): string | null {
  if (names.size < 2 || !one.places.length) return null;
  return `在${one.places.map((id) => `「${names.get(id) ?? '已移除的备份位置'}」`).join('')}`;
}

/** 来源的名字；后面写的那样已经带着它的不写（拖进来的文件：不写成「图片 · 图片 1 张」） */
function sourceName(one: Difference, contents: string): string | null {
  const name = sourceById(one.source)?.name;
  return name && !contents.includes(`${name} `) ? name : null;
}

/** 一条下面那行小字：「X · 图片 8 张 · 3.1 MB · 11月30日从本机删除」，有几个备份位置时后面写在哪几个里 */
export function lineText(one: Difference, now: Date, names: PlaceNames): string {
  const contents = contentsText(one);
  return [sourceName(one, contents), contents, one.bytes !== null && sizeText(one.bytes), `${dateText(one.at, now)}${WHEN[one.kind]}`, placesText(one, names)]
    .filter(Boolean)
    .join(' · ');
}

/** 标红写在那行小字后面的：上回没做成的原因；备份里也没有的本机异常 */
export const problemText = (one: Difference): string | null => one.problem ?? (missing(one) ? '备份中没有，可从原网站重新下载' : null);

export const sumText = (sum: Sum) => (sum.bytes ? `${sum.count} 条 · ${sizeText(sum.bytes)}` : `${sum.count} 条`);

const cancelText = (count: number) => `取消 ${count} 条的处理方式`;

/** 第 1 步页脚左边：这一回改了几条 */
export function planText(plan: Plan): string {
  const parts = [
    plan.restore.count && `恢复 ${plan.restore.count} 条`,
    plan.keep.count && `只留在备份 ${plan.keep.count} 条`,
    plan.delete.count && `删除 ${plan.delete.count} 条`,
    plan.cancel && cancelText(plan.cancel),
  ].filter(Boolean);
  return parts.length ? parts.join('，') : '尚未选择处理方式';
}

/** 确认那一步页脚左边：上面三行不说的那两样（只留在备份的不用做什么，取消的只是改回没决定） */
export const keepText = (plan: Plan): string =>
  [plan.keep.count && `${plan.keep.count} 条只留在备份，不做更改`, plan.cancel && cancelText(plan.cancel)].filter(Boolean).join('，');

/** 列表下面那一排左边：选了几条，或者跳过了几条 */
export function barText(sum: Sum, skipped: Skipped): string {
  if (skipped.lost) return `已跳过 ${skipped.lost} 条原网站已不存在的内容，如需删除请单独选择`;
  if (skipped.missing) return `已跳过 ${skipped.missing} 条备份中没有的内容`;
  return sum.count ? `已选 ${sumText(sum)}` : '选择要处理的内容';
}

/** 备份页那一行：还没定的有几处；没有要定的时，正在恢复的、没恢复成的、只留在备份的（以后还能改主意）也给一行。什么都没有是 null。
 *  正在等着删的另有一行（deleteLine） */
export function tidyLine(counts: TidyCounts | null): { label: string; desc: string; tone?: 'warn' | 'error' } | null {
  if (!counts) return null;
  const { only, broken, kept, restoring, failed, message } = counts;
  const notes = [
    only && `仅在备份 ${only} 条`,
    broken && `本机异常 ${broken} 条`,
    restoring && `正在恢复 ${restoring} 条`,
    failed && `${failed} 条未能恢复`,
    kept && `${kept} 条只留在备份`,
  ].filter((one): one is string => !!one);
  if (!notes.length) return null;
  const tone = failed ? 'error' : broken || message ? 'warn' : undefined;
  const label = only + broken ? `备份与本机有 ${only + broken} 处不同` : restoring ? `正在从备份恢复 ${restoring} 条` : failed ? `${failed} 条未能恢复` : `${kept} 条只留在备份`;
  // 没有要定的：标题说的就是 notes 的头一样，小字里不再说一遍
  const rest = only + broken ? notes : notes.slice(1);
  const desc = [rest.join(' · '), message].filter(Boolean).join('；');
  return { label, desc, ...(tone ? { tone } : {}) };
}

/** 备份页等着删的那一行：几条、什么时候删（过了期限还没删的：下回备份时删）、多大（还没列出来是 null）；
 *  没删成的（存储桶开了防删除……）写后台说的原因、标黄（不然一直写着下次备份时删，其实删不掉） */
export function deleteLine(
  count: number,
  due: Date | null,
  bytes: number | null,
  now: Date,
  why: string | null = null,
): { label: string; desc: string; tone?: 'warn' } {
  const later = due && due.getTime() > now.getTime();
  const label = later ? `${count} 条将于 ${dateText(due, now)}从备份删除` : `${count} 条等待从备份删除`;
  if (why) return { label, desc: `${why}，稍后自动重试`, tone: 'warn' };
  return { label, desc: [bytes ? `约 ${sizeText(bytes)}` : null, later ? '删除前可撤销' : '下次备份时删除，删除前可撤销'].filter(Boolean).join('，') };
}

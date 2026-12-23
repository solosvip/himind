// 确认、整理那一步写的字（备份整理第 05、06 张，照用户点过头的小样）：上面按先后三件事各一行（恢复到本机 → 备份 → 从备份删除），
// 没开始写要做什么，开始以后写做到哪了（progress.ts 算的）；下面每一条做完以后右边写成没成。只算字，不碰界面。
import type { IconName } from '../../icons';
import { sizeText } from '../../shared';
import type { Choice, Difference, Plan, Sum } from './model';
import type { DropWhen, Progress, Step } from './progress';
import { CHOICE_NAME, FAILED_NAME, problemText, sumText } from './texts';

/** 一个备份位置：名字、现在连着没有、上回备份传了多少（还没备份过是 null） */
export interface Place {
  name: string;
  reachable: boolean;
  added: number | null;
}

/** 三件事：恢复到本机、备份、从备份删除 */
export type RunId = 'restore' | 'backup' | 'erase';

/** 一行：none 是这一回这件事不用做（名字画浅）；step 是开始以后做到哪了；tone 是那行小字标红、标黄 */
export interface RunRow {
  id: RunId;
  name: string;
  sum: string;
  none: boolean;
  step: Step | null;
  text: string;
  tone?: 'error' | 'warn';
}

export interface RunInput {
  plan: Plan;
  when: DropWhen;
  /** 还没开始是 null */
  progress: Progress | null;
  places: readonly Place[];
  /** 7 天后是哪天（「12月12日」） */
  day: string;
}

const quoted = (places: readonly Place[]) => places.map((one) => `「${one.name}」`).join('');

function restoreText({ plan, progress, places }: RunInput): string {
  const { count } = plan.restore;
  const step = progress?.restore;
  if (!count) return '没有要恢复的内容';
  if (!step) return '从备份取回，放到资料库中原来的位置';
  if (step.state === 'progress') return `正在恢复 ${step.count} / ${count} 条`;
  if (step.state === 'idle') return progress.message ?? (places.some((one) => one.reachable) ? '等待当前备份任务完成后开始' : '备份位置连接后开始');
  if (step.state === 'failed') return [step.count && `已恢复 ${step.count} 条`, `${step.failed} 条未能恢复，可在「整理备份」中重试`].filter(Boolean).join('，');
  return `已恢复 ${step.count} 条`;
}

function backupText({ plan, when, progress, places, day }: RunInput): string {
  const here = places.filter((one) => one.reachable);
  const away = places.filter((one) => !one.reachable);
  const target = here.length ? `备份到${quoted(here)}` : '';
  const awayText = away.length ? `${quoted(away)}连接后${here.length ? '自动备份' : '开始'}` : '';
  const step = progress?.backup;
  // 只恢复的：后台取回以后接着备份一回，不用等
  if (!plan.delete.count) return plan.restore.count ? '恢复完成后自动备份一次' : '没有要删除的内容，无需备份';
  if (when === 'later') return `${day}删除前，先${target || '备份'}${awayText && `；${awayText}`}`;
  if (!step || step.state === 'idle') return [target, awayText].filter(Boolean).join('；') || '备份位置连接后开始';
  if (step.state === 'progress') return `正在${target}`;
  const added = here.reduce((sum, one) => sum + (one.added ?? 0), 0);
  return `已${target}${added ? `，新增 ${sizeText(added)}` : ''}${awayText && `；${awayText}`}`;
}

function eraseText({ plan, when, progress, day }: RunInput): string {
  const step = progress?.erase;
  if (!plan.delete.count) return '没有要删除的内容';
  if (when === 'later') return progress ? `${day}删除，在此之前可在「备份」中撤销` : `${day}前可撤销；之后从所有备份版本中删除，无法恢复`;
  if (!step) return '立即从所有备份版本中删除，无法恢复';
  if (step.state === 'done') return `已删除，释放约 ${sizeText(plan.delete.bytes)}`;
  if (step.state === 'progress') return `正在从备份删除 · ${step.value}%`;
  if (step.state === 'attention') return `${progress.eraseMessage ?? '未能从备份删除'}，稍后自动重试`;
  return '备份完成后开始删除';
}

function row(id: RunId, name: string, sum: Sum | null, none: boolean, step: Step | null, text: string): RunRow {
  const tone = step?.state === 'failed' ? 'error' : step?.state === 'attention' ? 'warn' : undefined;
  return { id, name, sum: sum?.count ? sumText(sum) : '', none, step, text, ...(tone ? { tone } : {}) };
}

/** 上面三行；7 天后删的，备份这一回不做（到期了才做），画浅 */
export function runRows(input: RunInput): RunRow[] {
  const { plan, when, progress } = input;
  const { restore, delete: drop } = plan;
  return [
    row('restore', '恢复到本机', restore, !restore.count, progress?.restore ?? null, restoreText(input)),
    row('backup', '备份', null, !drop.count || when === 'later', progress?.backup ?? null, backupText(input)),
    row('erase', '从备份删除', drop, !drop.count, progress?.erase ?? null, eraseText(input)),
  ];
}

/** 下面一条做完以后右边写的：done 打勾、later 到期再删、failed 没成（原因标红写在那行小字后面） */
export interface ItemResult {
  text: string;
  icon: IconName;
  mark: 'done' | 'later' | 'failed';
  problem?: string;
}

/** 一条做完以后右边写什么：还没做完是 null。恢复的照做完以后重新列出来的看（after：还在、带着原因的是没成） */
export function resultOf(
  one: Difference,
  choice: Choice | null,
  { progress, after, when, day }: { progress: Progress | null; after: ReadonlyMap<string, Difference> | null; when: DropWhen; day: string },
): ItemResult | null {
  if (!progress) return null;
  if (choice === 'delete' && when === 'later') return { text: `${day}删除`, icon: 'clock', mark: 'later' };
  if (choice === 'delete') return progress.erase.state === 'done' ? { text: '已删除', icon: 'check', mark: 'done' } : null;
  if (choice === 'restore') {
    if (progress.restore.state !== 'done' && progress.restore.state !== 'failed') return null;
    // 还没重新列出来：都成了才写已恢复，有没成的等列出来看是哪几条
    if (!after) return progress.restore.state === 'done' ? { text: '已恢复', icon: 'check', mark: 'done' } : null;
    const left = after.get(one.key);
    if (left?.problem) return { text: FAILED_NAME, icon: 'alert', mark: 'failed', problem: problemText(left) ?? undefined };
    return { text: '已恢复', icon: 'check', mark: 'done' };
  }
  return { text: choice === 'keep' ? CHOICE_NAME.only.keep! : '已取消', icon: 'check', mark: 'done' };
}

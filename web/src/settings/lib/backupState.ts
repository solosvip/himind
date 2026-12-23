// 设置「备份」每一行写什么（第 1 段第 27 张工单）：照后台说的现在怎样，写成一眼看懂的一句。
// 最上面一行说整体：正在备份到哪；没在备份就说上次怎样。每个目的地一行说它自己上次怎样、现在连没连着。
// 第 29 张：传完接着清过期旧版本时也说一声；某个目的地 3 天没备份成了，那一行和最上面一行标黄。
// 第 30 张：恢复演练没通过的，那一行和最上面一行也标黄；「备份方式」里「恢复演练」那一行（drillLine）、演练完弹的那一句（drillDoneText）。
// 第 30 张：改备份密码——正在换说换到哪个；还是旧密码的那一行补一句、「备份密码」那一行说哪几个（passwordLine）；换完弹的那一句（passwordDoneText）。
import { type Backup, type BackupDestination } from '../../bridge';
import type { MarkState } from '../../parts';
import { agoText, sizeText } from '../../shared';

export interface Line {
  /** 排在最前面、标成深橙的几个字（未连接）；后面的照旧灰字 */
  flag?: string;
  text: string;
  tone?: 'error' | 'warn';
}

/** 「剩余约 12 秒」「剩余约 3 分钟」；估不出来不写 */
export function leftText(seconds: number | null): string {
  if (seconds === null) return '';
  if (seconds < 60) return ` · 剩余约 ${Math.max(seconds, 1)} 秒`;
  return ` · 剩余约 ${Math.round(seconds / 60)} 分钟`;
}

/** 最上面那一行：左边一句、下面一行小字 */
export function summary(backup: Backup, now: Date): { label: string; desc: Line } {
  const { running, destinations } = backup;
  if (running) {
    if (running.phase === 'snapshot') return { label: '正在备份', desc: { text: '正在创建数据库快照' } };
    const target = destinations.find((one) => one.id === running.destination);
    if (running.phase === 'prune') return { label: '正在备份', desc: { text: `正在清理「${target?.name ?? '备份'}」中的过期版本（每周一次）` } };
    if (running.phase === 'drill') return { label: '正在恢复演练', desc: { text: `正在对「${target?.name ?? '备份'}」进行恢复演练` } };
    if (running.phase === 'password') return { label: '正在更改备份密码', desc: { text: target ? `正在为「${target.name}」更换新密码` : '即将为各个备份位置更换新密码' } };
    if (running.phase === 'restore') return { label: '正在从备份恢复', desc: { text: target ? `正在从「${target.name}」恢复图片和视频` : '正在恢复图片和视频' } };
    if (running.phase === 'erase') return { label: '正在从备份删除', desc: { text: `正在从「${target?.name ?? '备份'}」删除图片和视频` } };
    // 几成、还要多久写在那个目的地那一行（带进度条），这里只说传到哪
    return { label: '正在备份', desc: { text: `正在备份到「${target?.name ?? '备份'}」` } };
  }
  if (!destinations.length) return { label: '尚未备份', desc: { text: '添加备份位置后即可开始备份' } };
  const done = destinations.filter((one) => one.lastAt);
  if (!done.length) return { label: '尚未备份', desc: { text: '点「立即备份」开始第一次备份' } };
  const latest = new Date(Math.max(...done.map((one) => one.lastAt!.getTime())));
  const failed = destinations.filter((one) => one.lastResult === 'failed').length;
  const partial = destinations.filter((one) => one.lastResult === 'partial').length;
  const stale = destinations.filter((one) => one.stale).length;
  const drillFailed = destinations.filter((one) => one.drill?.ok === false).length;
  // 新加的还没备份过：说几个好了、几个还没有，不说「均已完成」（待定第 161 张）；下一次备份连它一起，不算出事
  const notYet = destinations.length - done.length;
  const desc: Line = failed
    ? { text: `${agoText(latest, now)} · ${failed} 个备份位置备份失败，详见下方`, tone: 'error' }
    : stale
      ? { text: `${stale} 个备份位置已 ${STALE_DAYS} 天未成功备份，详见下方`, tone: 'warn' }
      : partial
        ? { text: '部分文件无法读取，未能备份，详见下方', tone: 'warn' }
        : drillFailed
          ? { text: `${drillFailed} 个备份位置恢复演练未通过，详见下方`, tone: 'warn' }
          : notYet
            ? { text: `${agoText(latest, now)} · ${done.length} 个备份位置已完成，${notYet} 个尚未备份` }
            : { text: destinations.length > 1 ? `${agoText(latest, now)} · ${destinations.length} 个备份位置均已完成` : `${agoText(latest, now)} · 已完成` };
  return { label: '上次备份', desc };
}

/** 多久没备份成算好久（后台的 BackupSchedule.staleAfter） */
export const STALE_DAYS = 3;

/** 一个目的地那一行左边的状态标记（待定第 35 张）：在传、在取回来、在删是进度圈，在清旧版本、演练、换密码是呼吸的点；
 *  没备份成红点，要留意的（标黄的那几种）黄点，还没备份过灰点，好好的绿勾 */
export function destinationMark(destination: BackupDestination, backup: Backup, line: Line): { state: MarkState; value?: number } {
  const { running } = backup;
  if (running?.destination === destination.id) return running.phase === 'upload' || running.phase === 'restore' || running.phase === 'erase' ? { state: 'progress', value: running.fraction * 100 } : { state: 'busy' };
  if (line.tone === 'error') return { state: 'failed' };
  if (line.tone === 'warn') return { state: 'attention' };
  return { state: destination.lastAt && destination.lastResult ? 'done' : 'idle' };
}

/** 一个目的地那一行的小字：3 天没备份成的、恢复演练没通过的（不是红字的那种）后面补一句、标黄 */
export function destinationLine(destination: BackupDestination, backup: Backup, now: Date): Line {
  const line = plainLine(destination, backup, now);
  if (line.tone === 'error' || backup.running?.destination === destination.id) return line;
  const more = [destination.stale && `已 ${STALE_DAYS} 天未成功备份`, destination.drill?.ok === false && '恢复演练未通过'].filter(Boolean);
  // 还是旧密码：不是出了事，补一句、不标黄
  const old = destination.oldPassword ? `${line.text}；仍在使用旧密码，连接后将自动更换` : line.text;
  return more.length ? { flag: [line.flag, ...more].filter(Boolean).join(' · '), text: old, tone: 'warn' } : { ...line, text: old };
}

function plainLine(destination: BackupDestination, backup: Backup, now: Date): Line {
  const { running } = backup;
  if (running?.phase === 'upload' && running.destination === destination.id) {
    return { text: `正在备份 · ${Math.round(running.fraction * 100)}%${leftText(running.secondsLeft)}` };
  }
  if (running?.phase === 'prune' && running.destination === destination.id) return { text: '备份完成，正在清理过期版本' };
  if (running?.phase === 'drill' && running.destination === destination.id) return { text: '正在恢复演练' };
  if (running?.phase === 'password' && running.destination === destination.id) return { text: '正在更换新密码' };
  if (running?.phase === 'restore' && running.destination === destination.id) return { text: `正在恢复 · ${Math.round(running.fraction * 100)}%` };
  if (running?.phase === 'erase' && running.destination === destination.id) return { text: `备份完成，正在从备份删除 · ${Math.round(running.fraction * 100)}%` };
  const flag = destination.reachable ? undefined : '未连接';
  if (!destination.lastAt || !destination.lastResult) {
    return destination.reachable ? { text: `尚未备份 · ${destination.location}` } : { flag, text: '尚未备份', tone: 'warn' };
  }
  const when = agoText(destination.lastAt, now);
  if (destination.lastResult === 'failed') return { text: `${when}备份失败 · ${destination.lastMessage ?? '原因未知'}`, tone: 'error' };
  const sent = destination.lastAdded !== null && destination.lastFiles !== null ? ` · ${destination.lastFiles} 个文件（${sizeText(destination.lastAdded)}）` : '';
  if (destination.lastResult === 'partial') return { text: `上次备份：${when}${sent}；${destination.lastMessage ?? '部分文件无法读取'}`, tone: 'warn' };
  return { flag, text: `上次备份：${when}${destination.lastFiles === 0 ? ' · 无更改' : sent}`, tone: flag && 'warn' };
}

/** 一次备份做完的提示：都成了说传了多少，有没成的说哪个 */
export function finishedText(backup: Backup): { text: string; ok: boolean } {
  const failed = backup.destinations.filter((one) => one.lastResult === 'failed');
  if (failed.length) return { text: `「${failed[0]!.name}」备份失败：${failed[0]!.lastMessage ?? '原因未知'}`, ok: false };
  const partial = backup.destinations.find((one) => one.lastResult === 'partial');
  if (partial) return { text: `备份完成，但${partial.lastMessage ?? '部分文件无法读取'}`, ok: false };
  const files = backup.destinations.reduce((sum, one) => Math.max(sum, one.lastFiles ?? 0), 0);
  return { text: files ? `备份完成：已备份 ${files} 个更改的文件` : '备份完成：无更改', ok: true };
}

/** 「备份方式」里「恢复演练」那一行的小字：正在演练哪个；有没通过的说哪个为什么（标黄）；都通过了说上回什么时候 */
export function drillLine(backup: Backup, now: Date): Line {
  const { running, destinations } = backup;
  if (running?.phase === 'drill') {
    const target = destinations.find((one) => one.id === running.destination);
    return { text: `正在对「${target?.name ?? '备份'}」进行恢复演练` };
  }
  const failed = destinations.filter((one) => one.drill?.ok === false);
  if (failed.length === 1) {
    const [one] = failed as [BackupDestination];
    return { text: `「${one.name}」${agoText(one.drill!.at, now)}未通过：${one.drill!.message ?? '原因未知'}`, tone: 'warn' };
  }
  if (failed.length) return { text: `${failed.length} 个备份位置未通过：${failed.map((one) => `「${one.name}」`).join('')}。可在「管理」中选择「恢复演练」重新检查`, tone: 'warn' };
  const done = destinations.flatMap((one) => (one.drill ? [one.drill.at] : []));
  const every = '每月自动进行一次';
  if (!done.length) return { text: `尚未进行 · ${every}` };
  const latest = new Date(Math.max(...done.map((at) => at.getTime())));
  return { text: `${agoText(latest, now)}${done.length > 1 ? '全部通过' : '已通过'} · ${every}` };
}

/** 点了演练、做完弹的那一句 */
export function drillDoneText(destination: BackupDestination | undefined): { text: string; ok: boolean } {
  const drill = destination?.drill;
  if (!destination || !drill) return { text: '恢复演练未完成，下次将重新进行', ok: false };
  if (!drill.ok) return { text: `「${destination.name}」恢复演练未通过：${drill.message ?? '原因未知'}`, ok: false };
  if (!drill.files) return { text: '恢复演练已通过：备份数据抽查正常（备份中暂无可比对的文件）', ok: true };
  return { text: `恢复演练已通过：随机还原的 ${drill.files} 个文件均与本机一致`, ok: true };
}

const names = (list: BackupDestination[]) => list.map((one) => `「${one.name}」`).join('');

/** 「备份密码」那一行的小字：设好了没有；有还是旧密码的说哪几个 */
export function passwordLine(backup: Backup): string {
  if (!backup.password) return '未设置，设置后才能添加备份位置';
  const old = backup.destinations.filter((one) => one.oldPassword);
  return old.length ? `已设置；${names(old)}仍在使用旧密码，连接后将自动更换` : '已设置 · 忘记后任何人都无法打开备份，请妥善保管';
}

/** 换完密码弹的那一句：都换好了说几个；有没连上的说哪几个连上以后自动换 */
export function passwordDoneText(backup: Backup): { text: string; ok: boolean } {
  const old = backup.destinations.filter((one) => one.oldPassword);
  if (old.length) return { text: `已更改备份密码；${names(old)}未连接，仍在使用旧密码，连接后将自动更换`, ok: true };
  const count = backup.destinations.length;
  return { text: count > 1 ? `已更改备份密码：${count} 个备份位置均已更换` : '已更改备份密码，以前的备份也将使用新密码打开', ok: true };
}

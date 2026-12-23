// 设置「备份」里「备份方式」那一组（第 1 段第 29 张工单）：下拉里有哪几种、选了哪种、下次大约几点、留几份历史版本，历史版本那一行的时间。
// 只算字，不碰页面，好单独测。规矩在后台（app/Sources/Agent/Backup/BackupSchedule.swift），这里照后台回的下次时间写。
import type { Backup, BackupSchedule } from '../../bridge';
import { dateText } from '../../shared';
import type { Line } from './backupState';

/** 下拉里的一种：每隔几小时的几种、每天一次、电脑空闲时、只手动 */
export type Choice = 'h1' | 'h2' | 'h3' | 'h6' | 'h12' | 'daily' | 'idle' | 'manual';

export const CHOICES: readonly { value: Choice; label: string }[] = [
  { value: 'h1', label: '每小时' },
  { value: 'h2', label: '每 2 小时' },
  { value: 'h3', label: '每 3 小时' },
  { value: 'h6', label: '每 6 小时' },
  { value: 'h12', label: '每 12 小时' },
  { value: 'daily', label: '每天一次' },
  { value: 'idle', label: '电脑空闲时' },
  { value: 'manual', label: '仅手动' },
];

/** 每天几点：0:00～23:00 */
export const HOURS: readonly { value: string; label: string }[] = Array.from({ length: 24 }, (_, hour) => ({ value: String(hour), label: `${hour}:00` }));

export function choiceOf(schedule: BackupSchedule): Choice {
  if (schedule.mode !== 'hours') return schedule.mode;
  return CHOICES.find((one) => one.value === `h${schedule.hours}`)?.value ?? 'h1';
}

/** 选了一种：每隔几小时的换 hours，别的换 mode；几点、插电照旧 */
export function withChoice(schedule: BackupSchedule, choice: Choice): BackupSchedule {
  if (choice.startsWith('h')) return { ...schedule, mode: 'hours', hours: Number(choice.slice(1)) };
  return { ...schedule, mode: choice as BackupSchedule['mode'] };
}

/** 留几份（后台的 BackupAPI.keep，这一版不能改） */
export const KEEP_TEXT = '保留最近 24 小时、30 天、12 周和 24 个月的版本';
export const KEEP_NOTE = '历史版本：24 小时内每小时保留一份，30 天内每天一份，12 周内每周一份，24 个月内每月一份，更早的每周清理一次。';

const DAY = 86_400_000;
const clock = (at: Date) => `${at.getHours()}:${String(at.getMinutes()).padStart(2, '0')}`;
/** at 那天比 now 那天晚几天（昨天是 -1） */
export const daysFrom = (at: Date, now: Date) =>
  Math.round((new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime() - new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()) / DAY);

/** 历史版本那一行：「今天 10:00」「昨天 9:05」「11月15日 10:00」「2025年11月15日 10:00」 */
export function versionText(at: Date, now: Date): string {
  const days = daysFrom(at, now);
  if (days === 0) return `今天 ${clock(at)}`;
  if (days === -1) return `昨天 ${clock(at)}`;
  return `${dateText(at, now)} ${clock(at)}`;
}

/** 下次几点：「15:00」「明天 3:00」「11月22日 3:00」 */
export function clockText(at: Date, now: Date): string {
  const days = daysFrom(at, now);
  if (days === 0) return clock(at);
  if (days === 1) return `明天 ${clock(at)}`;
  return `${dateText(at, now)} ${clock(at)}`;
}

/** 「什么时候备份」那一行下面的小字：下次大约几点，或者为什么现在不自动备份 */
export function nextText(backup: Backup, now: Date): Line {
  const { schedule } = backup;
  if (schedule.mode === 'manual') return { text: '仅在点「立即备份」时备份' };
  if (!backup.password || !backup.destinations.length) return { text: '添加备份位置后自动备份' };
  if (backup.running) return { text: '正在备份' };
  if (schedule.onlyOnPower && backup.onBattery) return { text: '正在使用电池，接通电源后自动备份', tone: 'warn' };
  if (schedule.mode === 'idle') return { text: '电脑闲置 10 分钟后备份，每天至少备份一次' };
  if (!backup.nextAt) return { text: '外接硬盘未连接，连接后自动备份' };
  if (backup.nextAt.getTime() <= now.getTime()) return { text: '即将自动备份' };
  const at = clockText(backup.nextAt, now);
  return { text: `预计下次备份：${at}` };
}

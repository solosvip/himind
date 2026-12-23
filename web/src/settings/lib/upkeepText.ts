// 设置「统计」的「后台与备份」三行写什么（统计页第 05 张，照用户看过的小样）：后台这次开了多久、最近 30 天自动重启几次；
// 浏览器插件上次来说话是什么时候（照「收集」页的说法，几分钟内来过算已连接）；上次备份是什么时候、成没成、有几个备份位置
// （照「备份」页最上面那一行的说法：好久没备份成、恢复演练没通过的标黄，有备份失败的标红）。
import type { Backup, PluginStatus } from '../../bridge';
import { agoText } from '../../shared';
import { STALE_DAYS, summary, type Line } from './backupState';
import { pluginState } from './pluginState';

const MINUTE = 60_000;

/** 开了多久：「3 天 4 小时」「5 小时 12 分钟」「12 分钟」「不到 1 分钟」，整点不写「0 小时」「0 分钟」 */
export function uptimeText(startedAt: Date, now: Date): string {
  const minutes = Math.floor((now.getTime() - startedAt.getTime()) / MINUTE);
  if (minutes < 1) return '不到 1 分钟';
  const days = Math.floor(minutes / (24 * 60));
  const hours = Math.floor((minutes % (24 * 60)) / 60);
  const rest = minutes % 60;
  if (days > 0) return hours ? `${days} 天 ${hours} 小时` : `${days} 天`;
  if (hours > 0) return rest ? `${hours} 小时 ${rest} 分钟` : `${hours} 小时`;
  return `${rest} 分钟`;
}

export function restartsText(restarts: number): string {
  return restarts ? `最近 30 天自动重启 ${restarts} 次` : '最近 30 天没有自动重启';
}

/** 一行右边写的（tone 标红标黄）、下面那行小字（null 是不写小字） */
export interface Brief {
  value: string;
  tone?: Line['tone'];
  desc: Line | null;
}

export function pluginBrief(status: PluginStatus, now: Date): Brief {
  const state = pluginState(status, now);
  if (state.kind === 'never') return { value: '从未连接', desc: { text: '在「收集」中查看安装方法' } };
  const value = state.kind === 'connected' ? '已连接' : `${agoText(status.seenAt!, now)}连接过`;
  return { value, desc: { text: status.savedAt ? `${agoText(status.savedAt, now)}保存过内容` : '尚未保存过内容' } };
}

export function backupBrief(backup: Backup, now: Date): Brief {
  const { destinations, running } = backup;
  // 正在备份、演练、换密码……：和「备份」页最上面那一行一样说正在做什么
  if (running) {
    const top = summary(backup, now);
    return { value: top.label, desc: top.desc };
  }
  if (!destinations.length) return { value: '尚未设置', desc: { text: '在「备份」中添加备份位置后开始备份' } };
  const where = `${destinations.length} 个备份位置`;
  const done = destinations.filter((one) => one.lastAt);
  if (!done.length) return { value: '尚未备份', desc: { text: where } };
  const latest = new Date(Math.max(...done.map((one) => one.lastAt!.getTime())));
  const count = (pick: (one: (typeof destinations)[number]) => boolean) => destinations.filter(pick).length;
  const failed = count((one) => one.lastResult === 'failed');
  const partial = count((one) => one.lastResult === 'partial');
  const stale = count((one) => one.stale);
  const drill = count((one) => one.drill?.ok === false);
  const result = failed ? '备份失败' : partial ? '部分文件未能备份' : '备份成功';
  const more = [
    failed && destinations.length > 1 && `${failed} 个备份失败`,
    // 新加的还没备份过（待定第 161 张，和「备份」页最上面那一行一样说出来）
    done.length < destinations.length && `${destinations.length - done.length} 个尚未备份`,
    stale && `${stale} 个已 ${STALE_DAYS} 天未成功备份`,
    drill && `${drill} 个恢复演练未通过`,
  ].filter(Boolean);
  // 上次那一回没成：右边标红（部分文件没备份标黄）；好久没备份成、恢复演练没通过：小字标黄
  const tone = failed ? 'error' : partial ? 'warn' : undefined;
  const desc: Line = { text: [where, ...more].join('，'), tone: stale || drill ? 'warn' : undefined };
  return { value: `${agoText(latest, now)}，${result}`, tone, desc };
}

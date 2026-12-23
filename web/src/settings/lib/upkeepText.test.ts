// 设置「统计」的「后台与备份」三行写什么（统计页第 05 张）。
import { describe, expect, it } from 'vitest';
import type { Backup, BackupDestination } from '../../bridge';
import { backupBrief, pluginBrief, restartsText, uptimeText } from './upkeepText';

const now = new Date('2026-12-05T12:00:00');
const ago = (minutes: number) => new Date(now.getTime() - minutes * 60_000);

const destination = (name: string, change: Partial<BackupDestination> = {}): BackupDestination => ({
  id: name, kind: 'folder', name, location: `/Volumes/${name}/himind备份`, reachable: true,
  lastAt: ago(180), lastResult: 'ok', lastMessage: null, lastAdded: 0, lastFiles: 0, lastOkAt: ago(180),
  stale: false, drill: null, oldPassword: false, other: null, ...change,
});
const backup = (destinations: BackupDestination[], running: Backup['running'] = null): Backup => ({
  password: true, destinations, running, schedule: { mode: 'auto', onlyOnPower: false, wifi: [] } as unknown as Backup['schedule'],
  nextAt: null, onBattery: false, tidy: null,
});

describe('后台与备份写什么', () => {
  it('后台开了多久：往下取整，整点不写「0 小时」「0 分钟」（防：写成「3 天 0 小时」、开了 59 秒写成 1 分钟）', () => {
    expect([0.98, 1, 59, 60, 61, 24 * 60 - 1, 24 * 60, 3 * 24 * 60 + 4 * 60 + 10].map((m) => uptimeText(ago(m), now)))
      .toEqual(['不到 1 分钟', '1 分钟', '59 分钟', '1 小时', '1 小时 1 分钟', '23 小时 59 分钟', '1 天', '3 天 4 小时']);
  });

  it('最近 30 天自动重启几次：一次都没有不写「0 次」', () => {
    expect(restartsText(1)).toBe('最近 30 天自动重启 1 次');
    expect(restartsText(0)).toBe('最近 30 天没有自动重启');
  });

  it('浏览器插件：几分钟内来过算已连接，隔久了写多久前连接过，从没来过说去哪装；小字写多久前保存过（和「收集」里插件那一行一个说法）', () => {
    const plugin = (seenAt: Date | null, savedAt: Date | null) => ({ seenAt, savedAt, version: null, bundled: null, stuck: false });
    expect(pluginBrief(plugin(ago(2), ago(18)), now)).toEqual({ value: '已连接', desc: { text: '18分钟前保存过内容' } });
    expect(pluginBrief(plugin(ago(12), null), now)).toEqual({ value: '12分钟前连接过', desc: { text: '尚未保存过内容' } });
    expect(pluginBrief(plugin(null, null), now)).toEqual({ value: '从未连接', desc: { text: '在「收集」中查看安装方法' } });
  });

  it('上次备份：多久前、成没成，小字写几个备份位置；没设置、没备份过说清楚（防：没备份过写成「备份成功」）', () => {
    expect(backupBrief(backup([destination('T7'), destination('NAS', { lastAt: ago(600) })]), now))
      .toEqual({ value: '3小时前，备份成功', tone: undefined, desc: { text: '2 个备份位置', tone: undefined } });
    expect(backupBrief(backup([]), now)).toEqual({ value: '尚未设置', desc: { text: '在「备份」中添加备份位置后开始备份' } });
    expect(backupBrief(backup([destination('T7', { lastAt: null, lastResult: null, lastOkAt: null })]), now))
      .toEqual({ value: '尚未备份', desc: { text: '1 个备份位置' } });
    // 新加的还没备份过：小字说出来（待定第 161 张）
    expect(backupBrief(backup([destination('T7'), destination('NAS', { lastAt: null, lastResult: null, lastOkAt: null })]), now))
      .toEqual({ value: '3小时前，备份成功', tone: undefined, desc: { text: '2 个备份位置，1 个尚未备份', tone: undefined } });
  });

  it('没成的标出来：备份失败右边标红、几个里有几个失败写在小字；好久没备份成、恢复演练没通过小字标黄（防：演练没通过还说备份好好的）', () => {
    const failed = backupBrief(backup([destination('T7', { lastResult: 'failed' })]), now);
    expect(failed).toMatchObject({ value: '3小时前，备份失败', tone: 'error', desc: { text: '1 个备份位置' } });
    expect(backupBrief(backup([destination('T7', { lastResult: 'failed' }), destination('NAS')]), now).desc?.text).toBe('2 个备份位置，1 个备份失败');
    expect(backupBrief(backup([destination('T7', { lastResult: 'partial' })]), now)).toMatchObject({ value: '3小时前，部分文件未能备份', tone: 'warn' });
    const drill = { at: ago(60), ok: false, files: 20, message: '有 1 个文件与本机不一致' };
    expect(backupBrief(backup([destination('T7', { stale: true }), destination('NAS', { drill })]), now))
      .toMatchObject({ value: '3小时前，备份成功', desc: { text: '2 个备份位置，1 个已 3 天未成功备份，1 个恢复演练未通过', tone: 'warn' } });
  });

  it('正在备份：和「备份」页最上面一样说正在备份到哪', () => {
    const running = { phase: 'upload', destination: 'T7', fraction: 0.4, secondsLeft: null } as unknown as Backup['running'];
    expect(backupBrief(backup([destination('T7')], running), now)).toEqual({ value: '正在备份', desc: { text: '正在备份到「T7」' } });
  });
});

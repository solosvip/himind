// 设置「备份」每一行写什么（第 1 段第 27 张工单）：正在备份说传到哪、几成；没在备份说上次怎样，没成、有文件读不到、硬盘没连着都看得出来。
import { describe, expect, test } from 'vitest';
import { STANDARD_SCHEDULE, type Backup, type BackupDestination } from '../../bridge';
import { destinationLine, destinationMark, drillDoneText, drillLine, finishedText, leftText, passwordDoneText, passwordLine, summary } from './backupState';

const now = new Date('2026-11-19T10:00:00Z');
const minutesAgo = (n: number) => new Date(now.getTime() - n * 60_000);
const disk = (patch: Partial<BackupDestination> = {}): BackupDestination => ({
  id: 'a', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, lastAt: null, lastResult: null, lastMessage: null, lastAdded: null, lastFiles: null,
  lastOkAt: null, stale: false, drill: null, oldPassword: false, other: null, ...patch,
});
const backup = (destinations: BackupDestination[], running: Backup['running'] = null): Backup => ({
  password: true, destinations, running, schedule: STANDARD_SCHEDULE, nextAt: null, onBattery: false, tidy: null,
});

describe('最上面那一行', () => {
  test('正在备份：先说拍快照，再说传到哪个（几成写在那个目的地那一行，不重复）', () => {
    expect(summary(backup([disk()], { phase: 'snapshot', destination: null, fraction: 0, secondsLeft: null }), now).desc.text).toBe('正在创建数据库快照');
    const uploading = summary(backup([disk()], { phase: 'upload', destination: 'a', fraction: 0.456, secondsLeft: 125 }), now);
    expect(uploading).toEqual({ label: '正在备份', desc: { text: '正在备份到「T7」' } });
  });

  test('没在备份：没加过、加了没备份过、都好了、有没成的、有读不到的各说各的', () => {
    expect(summary(backup([]), now).desc.text).toBe('添加备份位置后即可开始备份');
    expect(summary(backup([disk()]), now)).toEqual({ label: '尚未备份', desc: { text: '点「立即备份」开始第一次备份' } });
    const good = disk({ lastAt: minutesAgo(3), lastResult: 'ok' });
    expect(summary(backup([good, { ...good, id: 'b', lastAt: minutesAgo(30) }]), now)).toEqual({ label: '上次备份', desc: { text: '3分钟前 · 2 个备份位置均已完成' } });
    // 待定第 161 张：新加的备份位置还没备份过，不能说「均已完成」（原来只要有一个备份过就说全都好了）
    expect(summary(backup([good, disk({ id: 'b' }), disk({ id: 'c' })]), now)).toEqual({ label: '上次备份', desc: { text: '3分钟前 · 1 个备份位置已完成，2 个尚未备份' } });
    const failed = disk({ id: 'b', lastAt: minutesAgo(1), lastResult: 'failed' });
    expect(summary(backup([good, failed]), now).desc).toEqual({ text: '1分钟前 · 1 个备份位置备份失败，详见下方', tone: 'error' });
    expect(summary(backup([disk({ lastAt: minutesAgo(1), lastResult: 'partial' })]), now).desc.tone).toBe('warn');
  });
});

describe('每个目的地那一行', () => {
  test('左边的状态标记：在传是进度圈、到几成；在清旧版本这些是呼吸的点；没成红点、要留意黄点、没备份过灰点、好好的绿勾（防：一行有事看不出来）', () => {
    const mark = (destination: BackupDestination, all: Backup) => destinationMark(destination, all, destinationLine(destination, all, now));
    expect(mark(disk(), backup([disk()], { phase: 'upload', destination: 'a', fraction: 0.25, secondsLeft: null }))).toEqual({ state: 'progress', value: 25 });
    expect(mark(disk(), backup([disk()], { phase: 'prune', destination: 'a', fraction: 1, secondsLeft: null }))).toEqual({ state: 'busy' });
    expect(mark(disk({ id: 'b' }), backup([disk()], { phase: 'upload', destination: 'a', fraction: 0.25, secondsLeft: null })).state).toBe('idle');
    expect(mark(disk({ lastAt: minutesAgo(1), lastResult: 'failed' }), backup([])).state).toBe('failed');
    expect(mark(disk({ lastAt: minutesAgo(1), lastResult: 'ok', stale: true }), backup([])).state).toBe('attention');
    expect(mark(disk({ lastAt: minutesAgo(1), lastResult: 'ok', reachable: false }), backup([])).state).toBe('attention');
    expect(mark(disk(), backup([])).state).toBe('idle');
    expect(mark(disk({ lastAt: minutesAgo(1), lastResult: 'ok' }), backup([])).state).toBe('done');
  });

  test('正在传它：几成、还要多久；传别的时它照旧说上次', () => {
    const running = { phase: 'upload' as const, destination: 'a', fraction: 0.5, secondsLeft: 12 };
    expect(destinationLine(disk(), backup([disk()], running), now)).toEqual({ text: '正在备份 · 50% · 剩余约 12 秒' });
    expect(destinationLine(disk({ id: 'b' }), backup([disk()], running), now).text).toBe('尚未备份 · /Volumes/T7/himind备份');
  });

  test('上次的结果：成了写传了几个文件多大，没变化就说没变化；没成写原因；读不到写出来；没连着补一句', () => {
    const sent = disk({ lastAt: minutesAgo(3), lastResult: 'ok', lastAdded: 4_404_019, lastFiles: 23 });
    expect(destinationLine(sent, backup([]), now)).toEqual({ text: '上次备份：3分钟前 · 23 个文件（4.4 MB）' });
    expect(destinationLine(disk({ lastAt: minutesAgo(3), lastResult: 'ok', lastAdded: 300, lastFiles: 0 }), backup([]), now).text).toBe('上次备份：3分钟前 · 无更改');
    const failed = disk({ lastAt: minutesAgo(90), lastResult: 'failed', lastMessage: '备份密码与此位置的备份不匹配' });
    expect(destinationLine(failed, backup([]), now)).toEqual({ text: '1小时前备份失败 · 备份密码与此位置的备份不匹配', tone: 'error' });
    expect(destinationLine(disk({ lastAt: minutesAgo(3), lastResult: 'partial', lastMessage: '1 个文件无法读取，未能备份' }), backup([]), now).tone).toBe('warn');
    const away = disk({ reachable: false, lastAt: minutesAgo(3), lastResult: 'ok', lastAdded: 10, lastFiles: 1 });
    expect(destinationLine(away, backup([]), now)).toEqual({ flag: '未连接', text: '上次备份：3分钟前 · 1 个文件（不到 1 KB）', tone: 'warn' });
    expect(destinationLine(disk({ reachable: false }), backup([]), now)).toEqual({ flag: '未连接', text: '尚未备份', tone: 'warn' });
  });
});

test('做完的提示：都成了说传了多少；有没成的说是哪个、为什么', () => {
  expect(finishedText(backup([disk({ lastResult: 'ok', lastFiles: 23 })]))).toEqual({ text: '备份完成：已备份 23 个更改的文件', ok: true });
  expect(finishedText(backup([disk({ lastResult: 'ok', lastFiles: 0 })])).text).toBe('备份完成：无更改');
  expect(finishedText(backup([disk({ lastResult: 'ok' }), disk({ id: 'b', name: '旧硬盘', lastResult: 'failed', lastMessage: '找不到' })]))).toEqual({ text: '「旧硬盘」备份失败：找不到', ok: false });
  expect(leftText(null)).toBe('');
  expect(leftText(0)).toBe(' · 剩余约 1 秒');
});

describe('自动备份（第 29 张）', () => {
  test('传完接着清过期旧版本：最上面和那一行都说一声（防：转着圈不知道在干嘛）', () => {
    const pruning = backup([disk()], { phase: 'prune', destination: 'a', fraction: 0, secondsLeft: null });
    expect(summary(pruning, now).desc.text).toBe('正在清理「T7」中的过期版本（每周一次）');
    expect(destinationLine(disk(), pruning, now)).toEqual({ text: '备份完成，正在清理过期版本' });
  });

  test('3 天没备份成：那一行补一句、标黄，最上面也说；红字（上回没成）照旧红', () => {
    const old = disk({ lastAt: minutesAgo(4 * 24 * 60), lastResult: 'ok', lastFiles: 3, lastAdded: 2048, reachable: false, stale: true });
    expect(destinationLine(old, backup([old]), now)).toEqual({ flag: '未连接 · 已 3 天未成功备份', text: '上次备份：11月15日 · 3 个文件（2 KB）', tone: 'warn' });
    expect(summary(backup([old, disk({ id: 'b', lastAt: minutesAgo(5), lastResult: 'ok' })]), now).desc).toEqual({ text: '1 个备份位置已 3 天未成功备份，详见下方', tone: 'warn' });
    const failed = disk({ lastAt: minutesAgo(10), lastResult: 'failed', lastMessage: '连不上', stale: true });
    expect(destinationLine(failed, backup([failed]), now).tone).toBe('error');
  });
});

describe('恢复演练（第 30 张）', () => {
  const good = disk({ lastAt: minutesAgo(3), lastOkAt: minutesAgo(3), lastResult: 'ok', lastFiles: 0 });
  const passed = { ...good, drill: { at: minutesAgo(90), ok: true, files: 20, message: null } };
  const failed = { ...good, id: 'b', name: 'NAS', drill: { at: minutesAgo(5), ok: false, files: 20, message: '有 1 个文件与本机不一致：收藏/a.webp' } };

  test('正在演练：最上面、那一行、「恢复演练」那一行都说在演练哪个', () => {
    const drilling = backup([good], { phase: 'drill', destination: 'a', fraction: 0, secondsLeft: null });
    expect(summary(drilling, now).label).toBe('正在恢复演练');
    expect(destinationLine(good, drilling, now)).toEqual({ text: '正在恢复演练' });
    expect(drillLine(drilling, now).text).toBe('正在对「T7」进行恢复演练');
  });

  test('「恢复演练」那一行：没做过说每月一次；都通过说上回什么时候；没通过的说哪个为什么、标黄', () => {
    expect(drillLine(backup([good]), now)).toEqual({ text: '尚未进行 · 每月自动进行一次' });
    expect(drillLine(backup([passed]), now)).toEqual({ text: '1小时前已通过 · 每月自动进行一次' });
    expect(drillLine(backup([passed, failed]), now)).toEqual({ text: '「NAS」5分钟前未通过：有 1 个文件与本机不一致：收藏/a.webp', tone: 'warn' });
    expect(drillLine(backup([failed, { ...failed, id: 'c', name: 'OSS' }]), now).tone).toBe('warn');
  });

  test('没通过：那一行补一句、标黄，最上面也说（防：演练没通过，备份页还是一片好）', () => {
    expect(destinationLine(failed, backup([failed]), now)).toEqual({ flag: '恢复演练未通过', text: '上次备份：3分钟前 · 无更改', tone: 'warn' });
    expect(summary(backup([passed, failed]), now).desc).toEqual({ text: '1 个备份位置恢复演练未通过，详见下方', tone: 'warn' });
    expect(destinationLine(passed, backup([passed]), now).tone).toBeUndefined();
  });

  test('演练完弹的那一句：通过说还原了几个、都一致；没通过说哪个为什么', () => {
    expect(drillDoneText(passed)).toEqual({ text: '恢复演练已通过：随机还原的 20 个文件均与本机一致', ok: true });
    expect(drillDoneText(failed)).toEqual({ text: '「NAS」恢复演练未通过：有 1 个文件与本机不一致：收藏/a.webp', ok: false });
    expect(drillDoneText({ ...passed, drill: { ...passed.drill, files: 0 } }).text).toBe('恢复演练已通过：备份数据抽查正常（备份中暂无可比对的文件）');
  });
});

describe('改备份密码（第 30 张）', () => {
  const good = disk({ lastAt: minutesAgo(3), lastOkAt: minutesAgo(3), lastResult: 'ok', lastFiles: 0 });
  const away = disk({ id: 'b', name: '旧硬盘', reachable: false, lastAt: minutesAgo(3), lastOkAt: minutesAgo(3), lastResult: 'ok', lastFiles: 0, oldPassword: true });

  test('正在换：最上面说换到哪个，那一行说正在换', () => {
    const changing = backup([good, away], { phase: 'password', destination: 'a', fraction: 0, secondsLeft: null });
    expect(summary(changing, now)).toEqual({ label: '正在更改备份密码', desc: { text: '正在为「T7」更换新密码' } });
    expect(destinationLine(good, changing, now)).toEqual({ text: '正在更换新密码' });
    expect(summary(backup([good], { phase: 'password', destination: null, fraction: 0, secondsLeft: null }), now).desc.text).toBe('即将为各个备份位置更换新密码');
  });

  test('正在从备份恢复：最上面说从哪个恢复，那一行说到几成、带进度圈；还没轮到哪个时不写名字', () => {
    const restoring = backup([good, away], { phase: 'restore', destination: 'a', fraction: 0.426, secondsLeft: null });
    expect(summary(restoring, now)).toEqual({ label: '正在从备份恢复', desc: { text: '正在从「T7」恢复图片和视频' } });
    expect(destinationLine(good, restoring, now)).toEqual({ text: '正在恢复 · 43%' });
    expect(destinationMark(good, restoring, { text: '' })).toEqual({ state: 'progress', value: 42.6 });
    expect(summary(backup([good], { phase: 'restore', destination: null, fraction: 0, secondsLeft: null }), now).desc.text).toBe('正在恢复图片和视频');
  });

  test('正在从备份删除：最上面说从哪个删，那一行说到几成、带进度圈', () => {
    const erasing = backup([good, away], { phase: 'erase', destination: 'a', fraction: 0.426, secondsLeft: null });
    expect(summary(erasing, now)).toEqual({ label: '正在从备份删除', desc: { text: '正在从「T7」删除图片和视频' } });
    expect(destinationLine(good, erasing, now)).toEqual({ text: '备份完成，正在从备份删除 · 43%' });
    expect(destinationMark(good, erasing, { text: '' })).toEqual({ state: 'progress', value: 42.6 });
  });

  test('还是旧密码：那一行补一句、不另外标黄（防：以为出了事）；「备份密码」那一行说是哪几个', () => {
    expect(destinationLine(away, backup([good, away]), now)).toEqual({ flag: '未连接', text: '上次备份：3分钟前 · 无更改；仍在使用旧密码，连接后将自动更换', tone: 'warn' });
    expect(destinationLine({ ...away, reachable: true }, backup([good, away]), now)).toEqual({ text: '上次备份：3分钟前 · 无更改；仍在使用旧密码，连接后将自动更换' });
    expect(passwordLine(backup([good, away]))).toBe('已设置；「旧硬盘」仍在使用旧密码，连接后将自动更换');
    expect(passwordLine(backup([good]))).toBe('已设置 · 忘记后任何人都无法打开备份，请妥善保管');
    expect(passwordLine({ ...backup([]), password: false })).toBe('未设置，设置后才能添加备份位置');
  });

  test('换完弹的那一句：都换好了说几个；有没连上的说哪几个连上以后自动换', () => {
    expect(passwordDoneText(backup([good, { ...good, id: 'c', name: 'NAS' }]))).toEqual({ text: '已更改备份密码：2 个备份位置均已更换', ok: true });
    expect(passwordDoneText(backup([good])).text).toBe('已更改备份密码，以前的备份也将使用新密码打开');
    expect(passwordDoneText(backup([good, away])).text).toBe('已更改备份密码；「旧硬盘」未连接，仍在使用旧密码，连接后将自动更换');
  });
});

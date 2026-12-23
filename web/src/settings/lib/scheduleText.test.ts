// 「备份方式」那一组的字（第 1 段第 29 张工单）：下拉选哪种对得上后台的规矩，下次几点、为什么现在不备份一句话说清。
import { describe, expect, test } from 'vitest';
import { STANDARD_SCHEDULE, type Backup, type BackupDestination } from '../../bridge';
import { choiceOf, clockText, HOURS, nextText, versionText, withChoice } from './scheduleText';

const now = new Date(2026, 10, 19, 10, 0);
const at = (day: number, hour: number, minute = 0) => new Date(2026, 10, day, hour, minute);
const disk: BackupDestination = {
  id: 'a', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, lastAt: null, lastResult: null, lastMessage: null, lastAdded: null,
  lastFiles: null, lastOkAt: null, stale: false, drill: null, oldPassword: false, other: null,
};
const backup = (patch: Partial<Backup> = {}): Backup => ({
  password: true, destinations: [disk], running: null, schedule: STANDARD_SCHEDULE, nextAt: at(19, 11), onBattery: false, tidy: null, ...patch,
});

describe('下拉', () => {
  test('选哪种和后台的规矩对得上：每隔几小时的换 hours，别的换 mode，几点、插电照旧', () => {
    expect(choiceOf(STANDARD_SCHEDULE)).toBe('h1');
    expect(choiceOf({ ...STANDARD_SCHEDULE, hours: 6 })).toBe('h6');
    expect(choiceOf({ ...STANDARD_SCHEDULE, hours: 5 }), '后台不该回的：当每小时，不让下拉空着').toBe('h1');
    expect(choiceOf({ ...STANDARD_SCHEDULE, mode: 'daily' })).toBe('daily');
    const picked = withChoice({ mode: 'daily', hours: 1, hour: 3, onlyOnPower: true }, 'h12');
    expect(picked).toEqual({ mode: 'hours', hours: 12, hour: 3, onlyOnPower: true });
    expect(withChoice(picked, 'idle')).toEqual({ mode: 'idle', hours: 12, hour: 3, onlyOnPower: true });
    expect(HOURS.map((one) => one.label).slice(0, 2)).toEqual(['0:00', '1:00']);
    expect(HOURS).toHaveLength(24);
  });
});

describe('下次几点', () => {
  test('今天写几点、明天写「明天」、再往后写日期', () => {
    expect(clockText(at(19, 15), now)).toBe('15:00');
    expect(clockText(at(20, 3, 5), now)).toBe('明天 3:05');
    expect(clockText(at(22, 3), now)).toBe('11月22日 3:00');
  });

  test('照后台算的说；只手动、还没地方、正在备份、用着电池、空闲时、硬盘没连着、过了点各说各的', () => {
    expect(nextText(backup(), now)).toEqual({ text: '预计下次备份：11:00' });
    expect(nextText(backup({ nextAt: at(20, 3) }), now).text, '中文挨着中文不空格').toBe('预计下次备份：明天 3:00');
    expect(nextText(backup({ nextAt: at(22, 3) }), now).text, '挨着数字空一格').toBe('预计下次备份：11月22日 3:00');
    expect(nextText(backup({ schedule: { ...STANDARD_SCHEDULE, mode: 'manual' } }), now).text).toBe('仅在点「立即备份」时备份');
    expect(nextText(backup({ destinations: [] }), now).text).toBe('添加备份位置后自动备份');
    expect(nextText(backup({ running: { phase: 'snapshot', destination: null, fraction: 0, secondsLeft: null } }), now).text).toBe('正在备份');
    const onBattery = backup({ schedule: { ...STANDARD_SCHEDULE, onlyOnPower: true }, onBattery: true });
    expect(nextText(onBattery, now)).toEqual({ text: '正在使用电池，接通电源后自动备份', tone: 'warn' });
    expect(nextText(backup({ onBattery: true }), now).text, '没勾只在插电时：用电池照样说几点').toBe('预计下次备份：11:00');
    expect(nextText(backup({ schedule: { ...STANDARD_SCHEDULE, mode: 'idle' } }), now).text).toContain('电脑闲置 10 分钟后备份');
    expect(nextText(backup({ nextAt: null }), now).text).toBe('外接硬盘未连接，连接后自动备份');
    expect(nextText(backup({ nextAt: at(19, 9) }), now).text).toBe('即将自动备份');
  });
});

test('历史版本的时间：今天、昨天写出来，更早的写日期，往年的带年份', () => {
  expect(versionText(at(19, 9, 5), now)).toBe('今天 9:05');
  expect(versionText(at(18, 23), now)).toBe('昨天 23:00');
  expect(versionText(at(15, 10), now)).toBe('11月15日 10:00');
  expect(versionText(new Date(2025, 10, 15, 10), now)).toBe('2025年11月15日 10:00');
});

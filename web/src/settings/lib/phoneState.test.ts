// 设置「手机收集」那一行的话：每种情况说清楚是怎么回事、要去哪里改。
import { describe, expect, test } from 'vitest';
import type { PhoneInbox } from '../../bridge';
import { inboxLine } from './phoneState';

const base: PhoneInbox = { on: true, state: 'watching', message: null, collected: 0, collectedAt: null, shortcut: null, qr: null };
const now = new Date('2026-11-19T10:00:00+08:00');

describe('「从 iPhone 收」那一行', () => {
  test('开着：收过的写上次是什么时候，没收过的写多久出现在哪', () => {
    expect(inboxLine({ ...base, collected: 2, collectedAt: new Date('2026-11-19T09:57:00+08:00') }, now).text).toBe('已开启 · 3分钟前收到一条');
    expect(inboxLine(base, now).text).toBe('已开启，在 iPhone 上保存的内容会在几秒内出现');
  });

  test('关着：说清楚存进去的不会丢', () => {
    expect(inboxLine({ ...base, on: false, state: 'off' }, now)).toEqual({ text: '已关闭，期间存入的内容会在开启后一并接收' });
  });

  test('出了问题：红字说去哪里改；拒绝过读提醒事项的带「打开系统设置」（防：只写「出错了」，用户不知道怎么办）', () => {
    expect(inboxLine({ ...base, state: 'no_icloud' }, now)).toMatchObject({ tone: 'error', text: expect.stringContaining('提醒事项') });
    expect(inboxLine({ ...base, state: 'no_icloud' }, now).privacy).toBeUndefined();
    expect(inboxLine({ ...base, state: 'denied' }, now)).toMatchObject({ tone: 'error', privacy: true, text: expect.stringContaining('系统设置的「提醒事项」') });
    expect(inboxLine({ ...base, state: 'failed', message: '有一条未能接收，请稍后再试（详细信息已记录在后台日志中）' }, now)).toEqual({
      text: '有一条未能接收，请稍后再试（详细信息已记录在后台日志中）',
      tone: 'error',
    });
  });

  test('刚打开、在等用户允许：不是错，不标红', () => {
    expect(inboxLine({ ...base, state: 'checking' }, now)).toEqual({ text: '正在连接提醒事项，首次开启时请在弹窗中选择「允许」' });
  });
});

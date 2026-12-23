// Telegram 机器人那一行写什么、三步做到哪一步（第 1 段第 26 张工单）
import { describe, expect, test } from 'vitest';
import type { TelegramBot } from '../../bridge';
import { botLine, botSteps } from './telegramState';

const now = new Date('2026-11-19T10:00:00Z');
const bot = (part: Partial<TelegramBot>): TelegramBot => ({ state: 'off', bot: null, user: null, collected: 0, collectedAt: null, message: null, ...part });

describe('Telegram 机器人那一行', () => {
  test('还没连上、等第一句话、收着：各说现在该做什么', () => {
    expect(botLine(bot({}), now).text).toBe('按下方三个步骤设置一次即可');
    expect(botLine(bot({ state: 'waiting', bot: 'me_bot' }), now).text).toBe('已连接，等待你给 @me_bot 发送第一条消息');
    expect(botLine(bot({ state: 'bound', bot: 'me_bot', user: '@me' }), now).text).toBe('正在接收。在 X 中点分享，选择 Telegram 发送给它');
    expect(botLine(bot({ state: 'bound', bot: 'me_bot', user: '@me', collected: 1, collectedAt: new Date('2026-11-19T09:57:00Z') }), now).text).toBe(
      '正在接收 · 3分钟前收到一条',
    );
  });

  test('出了问题是红字，写清楚去哪里改（防：只写「出错了」）', () => {
    expect(botLine(bot({ state: 'unreachable', bot: 'me_bot' }), now)).toEqual({ text: '无法连接 Telegram。在中国大陆需开启代理，开启后约半分钟内自动连接', tone: 'error' });
    expect(botLine(bot({ state: 'bad_token', bot: 'me_bot' }), now).tone).toBe('error');
    expect(botLine(bot({ state: 'failed', bot: 'me_bot', message: 'Conflict' }), now).text).toBe('Telegram 返回错误：Conflict，稍后将自动重试');
  });
});

describe('三步做到哪一步', () => {
  test('没连上亮前两步；口令失效回到第二步；连上了亮第三步；认下账号以后不出三步', () => {
    expect(botSteps(bot({}))).toEqual(['now', 'now', 'later']);
    expect(botSteps(bot({ state: 'bad_token', bot: 'me_bot' }))).toEqual(['done', 'now', 'later']);
    expect(botSteps(bot({ state: 'waiting', bot: 'me_bot' }))).toEqual(['done', 'done', 'now']);
    expect(botSteps(bot({ state: 'bound', bot: 'me_bot', user: '@me' }))).toBeNull();
    // 连不上时：认过账号的不出三步，还没认的停在第三步
    expect(botSteps(bot({ state: 'unreachable', bot: 'me_bot', user: '@me' }))).toBeNull();
    expect(botSteps(bot({ state: 'unreachable', bot: 'me_bot' }))).toEqual(['done', 'done', 'now']);
  });
});

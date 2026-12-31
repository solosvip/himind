// 手机收集那几条的格式（第 1 段第 25 张工单；Telegram 机器人是第 26 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { BOT_FATHER, parsePhoneInbox, parseTelegramBot, parseWaiting, PHONE_INBOX_PATH, PRIVACY_SETTINGS, TELEGRAM_PATHS } from './phoneProtocol';
import { createShell, type Transport } from './shell';

describe('手机收件箱', () => {
  test('后台回的读得懂：字段名换成网页的写法、时间换成 Date', () => {
    expect(parsePhoneInbox(samples.phoneInbox)).toEqual({
      on: true,
      state: 'watching',
      message: null,
      collected: 2,
      collectedAt: new Date('2026-11-19T02:00:00Z'),
      shortcut: samples.phoneInbox.shortcut,
      qr: samples.phoneInbox.qr,
    });
  });

  test('没写的（还没收过、还没有快捷指令的链接）是 null；读不懂的整个不认', () => {
    const { collected_at: _at, shortcut: _link, qr: _qr, ...bare } = samples.phoneInbox;
    expect(parsePhoneInbox(bare)).toMatchObject({ collectedAt: null, shortcut: null, qr: null });
    expect(parsePhoneInbox({ ...samples.phoneInbox, state: 'sleeping' })).toBeNull();
    expect(parsePhoneInbox({ ...samples.phoneInbox, collected: -1 })).toBeNull();
    // 防：二维码那一栏混进别的地址，被当成图片去请求
    expect(parsePhoneInbox({ ...samples.phoneInbox, qr: 'https://example.com/a.png' })).toBeNull();
  });

  test('网页发的和样例一样：要现在怎样、打开、打开系统设置那一页（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.phone.inbox();
    void shell.phone.turn(true);
    shell.phone.openPrivacy();
    const web = samples.webToShell;
    const mine = sent.slice(-3);
    expect({ ...mine[0], id: web.requestPhoneInbox.id }).toEqual(web.requestPhoneInbox);
    expect({ ...mine[1], id: web.turnPhoneInbox.id }).toEqual(web.turnPhoneInbox);
    expect(mine[2]).toEqual(web.openPrivacy);
    expect(web.requestPhoneInbox.path).toBe(PHONE_INBOX_PATH);
    expect(web.openPrivacy.url).toBe(PRIVACY_SETTINGS);
  });
});

describe('收件箱那一页', () => {
  test('后台回的读得懂；有一条读不懂的整个不认（防：少了一条却当成全部）', () => {
    const links = samples.waiting.links;
    expect(parseWaiting(samples.waiting)).toEqual([
      { source: 'wechat', url: links[0]!.url, receivedAt: new Date('2026-11-19T02:00:00Z'), from: 'Telegram', site: null, fetch: null },
      { source: 'wechat', url: links[1]!.url, receivedAt: new Date('2026-11-18T02:00:00Z'), from: 'iPhone', site: null, fetch: null },
      { source: 'x', url: links[2]!.url, receivedAt: new Date('2026-11-17T02:00:00Z'), from: 'Telegram', site: null, fetch: null },
      { source: 'web', url: links[3]!.url, receivedAt: new Date('2026-11-16T02:00:00Z'), from: 'iPhone', site: 'blog.example.com', fetch: null },
      {
        source: 'github', url: links[4]!.url, receivedAt: new Date('2026-11-15T02:00:00Z'), from: 'Telegram', site: null,
        fetch: { state: 'failed', why: '项目不存在，或已设为私密', until: null, canRetry: true },
      },
      {
        source: 'github', url: links[5]!.url, receivedAt: new Date('2026-11-14T02:00:00Z'), from: 'iPhone', site: null,
        fetch: { state: 'paused', why: 'GitHub 限制了访问频率', until: new Date('2026-11-19T03:20:00Z'), canRetry: false },
      },
      {
        source: 'github', url: links[6]!.url, receivedAt: new Date('2026-11-13T02:00:00Z'), from: 'GitHub 星标', site: null,
        fetch: { state: 'failed', why: '项目不存在，或已设为私密', until: null, canRetry: true },
      },
      {
        source: 'github', url: links[7]!.url, receivedAt: new Date('2026-11-12T02:00:00Z'), from: 'GitHub 首页', site: null,
        fetch: { state: 'queued', why: null, until: null, canRetry: false },
      },
    ]);
    expect(parseWaiting({ links: [] })).toEqual([]);
    // 其他 AI 替用户存的（知识库第 07 张）
    expect(parseWaiting({ links: [{ ...links[0], via: 'assistant' }] })?.[0]?.from).toBe('其他 AI');
    expect(parseWaiting({ links: [{ ...links[0], via: 'helper' }] })?.[0]?.from).toBe('助手');
    const fetch = { state: 'paused', why: '为什么', can_retry: false };
    const odd = [{ ...fetch, state: 'asleep' }, { ...fetch, why: undefined }, { ...fetch, until: '明天' }, { ...fetch, can_retry: undefined }];
    for (const bad of [{ via: 'mail' }, { received_at: '昨天' }, { url: 'javascript:alert(1)' }, ...odd.map((one) => ({ fetch: one }))]) {
      expect(parseWaiting({ links: [links[0], { ...links[1], ...bad }] })).toBeNull();
    }
  });

  test('网页发的和样例一样：要名单、移出去、撤销、重试、用 Chrome 打开', () => {
    const sent: object[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    const web = samples.webToShell;
    const url = web.openInChrome.url;
    void shell.phone.waiting();
    void shell.phone.removeWaiting(url);
    void shell.phone.restoreWaiting(url);
    void shell.phone.retryWaiting(url);
    void shell.phone.addWaiting('https://github.com/made-up-author/fourth-lamp');
    void shell.phone.openInChrome(url);
    const wanted = [web.requestWaiting, web.removeWaiting, web.restoreWaiting, web.retryWaiting, web.addWaiting, web.openInChrome];
    const mine = sent.slice(-wanted.length);
    for (const [at, one] of wanted.entries()) expect({ ...mine[at], id: one.id }).toEqual(one);
  });
});

describe('Telegram 机器人', () => {
  test('后台回的读得懂；没写的是 null；读不懂的整个不认', () => {
    expect(parseTelegramBot(samples.telegramBot)).toEqual({
      state: 'bound',
      bot: 'himind_me_bot',
      user: '@me',
      collected: 3,
      collectedAt: new Date('2026-11-19T02:00:00Z'),
      message: null,
    });
    expect(parseTelegramBot({ state: 'off', collected: 0 })).toEqual({ state: 'off', bot: null, user: null, collected: 0, collectedAt: null, message: null });
    expect(parseTelegramBot({ ...samples.telegramBot, state: 'asleep' })).toBeNull();
    expect(parseTelegramBot({ ...samples.telegramBot, bot: undefined })).toBeNull();
    expect(parseTelegramBot({ ...samples.telegramBot, collected: -1 })).toBeNull();
  });

  test('网页发的和样例一样：要现在怎样、贴口令、换一个账号、断开、打开 BotFather', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.phone.bot();
    void shell.phone.connect('123456789:AAEfakefakefakefakefakefakefakefake');
    void shell.phone.rebind();
    void shell.phone.disconnect();
    shell.openLink(BOT_FATHER);
    const web = samples.webToShell;
    const mine = sent.slice(-5);
    expect({ ...mine[0], id: web.requestTelegram.id }).toEqual(web.requestTelegram);
    expect({ ...mine[1], id: web.connectTelegram.id }).toEqual(web.connectTelegram);
    expect({ ...mine[2], id: web.rebindTelegram.id }).toEqual(web.rebindTelegram);
    expect({ ...mine[3], id: web.removeTelegram.id }).toEqual(web.removeTelegram);
    expect(mine[4]).toEqual(web.openBotFather);
    expect(TELEGRAM_PATHS).toContain(web.connectTelegram.path);
  });
});


// 导入旧推文那几条的格式（第 1 段第 35 张工单）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { IMPORT_PATHS, parseImport } from './importProtocol';
import { createShell, type Transport } from './shell';

describe('导入旧推文', () => {
  test('后台回的导到哪了读得懂：没写的是 null；哪一步不认识、数不对就整个不认', () => {
    expect(parseImport(samples.oldTweetsImport)).toEqual({
      phase: 'running', path: '/Users/someone/旧服务/twitter.db', done: 1234, total: 19323, added: 1200, existing: 30, unreadable: 4, paused: false, message: null,
    });
    expect(parseImport({ phase: 'idle', done: 0, total: 0, added: 0, existing: 0, unreadable: 0, paused: false })).toMatchObject({ phase: 'idle', path: null });
    expect(parseImport({ ...samples.oldTweetsImport, phase: 'copying' })).toBeNull();
    expect(parseImport({ ...samples.oldTweetsImport, added: -1 })).toBeNull();
    expect(parseImport({ ...samples.oldTweetsImport, paused: 'no' })).toBeNull();
    expect(parseImport({ ...samples.oldTweetsImport, message: 3 })).toBeNull();
  });

  test('网页发的和样例一样：选旧推文数据库、要导到哪了、开始、暂停（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.oldTweets.pick();
    void shell.oldTweets.state();
    void shell.oldTweets.start('/Users/someone/旧服务/twitter.db');
    void shell.oldTweets.pause(true);
    const web = samples.webToShell;
    const mine = sent.slice(-4);
    (['pickTweetDatabase', 'requestImport', 'startImport', 'pauseImport'] as const).forEach((name, index) => expect({ ...mine[index], id: web[name].id }).toEqual(web[name]));
    expect(IMPORT_PATHS).toContain(web.startImport.path);
  });
});

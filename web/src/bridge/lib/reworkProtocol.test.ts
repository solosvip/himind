import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseRework, parseSamples, REWORK_PATHS } from './reworkProtocol';
import { createShell } from './shell';

describe('重新整理 GitHub 项目（GitHub这条线第 16 张）', () => {
  test('到哪了：读得懂后台写的；没写的是 null；读不懂的整个不认', () => {
    const { until, ...run } = samples.projectRework.run;
    expect(parseRework(samples.projectRework)).toEqual({ plans: [], run: { ...run, problem: null, until: new Date(until) } });
    expect(parseRework(samples.projectReworkIdle)).toEqual({ ...samples.projectReworkIdle, run: null });
    const bad = [null, {}, { plans: [{ mode: 'cover', count: 1 }] }, { plans: [], run: {} }, { plans: [], run: { ...run, phase: 'later' } },
      { plans: [], run: { ...run, done: -1 } }, { plans: [], run: { ...run, failed: [{ id: 9 }] } }];
    for (const one of bad) expect(parseRework(one)).toBeNull();
  });

  test('样本：新旧两份都读出来；少一份的整个不认', () => {
    const [one] = samples.projectReworkSamples.samples;
    expect(parseSamples(samples.projectReworkSamples)).toEqual([{ ...one, intro: { ...one!.intro, usage: null }, fresh: { ...one!.fresh, usage: null } }]);
    expect(parseSamples({ samples: [{ ...one, fresh: undefined }] })).toBeNull();
    expect(parseSamples({})).toBeNull();
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    void shell.rework.read();
    void shell.rework.act({ action: 'start', mode: 'tags' });
    void shell.rework.act({ action: 'proceed' });
    void shell.rework.act({ action: 'retry', id: 9 });
    void shell.rework.samples();
    const mine = sent.filter((one) => REWORK_PATHS.includes(String(one.path)));
    (['requestRework', 'startRework', 'proceedRework', 'retryRework', 'requestReworkSamples'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });
});

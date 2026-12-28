import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseGathering, PROMPTS_PATHS } from './promptsProtocol';
import { createShell } from './shell';

/** 接着的外框：发出去的都在 sent 里，answer 回最后那一条 */
function shellWith() {
  const sent: Record<string, unknown>[] = [];
  let receive: (raw: unknown) => void = () => {};
  const shell = createShell({
    post: (message) => void sent.push(message as unknown as Record<string, unknown>),
    listen: (handler) => void (receive = handler),
  });
  const answer = (status: number, body: unknown) => receive({ type: 'response', id: sent.at(-1)!.id, status, body });
  const offline = () => receive({ type: 'agent', online: false });
  return { shell, sent, answer, offline };
}

describe('整理提示词（提示词第 01 张）', () => {
  test('整理到哪了：读得懂后台写的；没写的是 0、null；不认得的一步整个不认', () => {
    expect(parseGathering(samples.gathering)).toEqual({ phase: 'done', made: 3, missed: 1, none: null, problem: null });
    expect(parseGathering(samples.gatheringNone)).toEqual({ phase: 'done', made: 0, missed: 0, none: '只讲了思路，没有给出全文', problem: null });
    expect(parseGathering(samples.gatheringHeld)).toEqual({ phase: 'waiting', made: 0, missed: 0, none: null, problem: '模型繁忙，稍后自动继续' });
    for (const bad of [null, {}, { phase: 'later' }, { phase: 'done', made: -1 }]) expect(parseGathering(bad)).toBeNull();
  });

  test('发给外框的两条和样例一样', () => {
    const { shell, sent } = shellWith();
    void shell.prompts.gather(7);
    void shell.prompts.gathering(7);
    const mine = sent.filter((one) => PROMPTS_PATHS.includes(String(one.path).split('?')[0]!));
    (['gatherPrompts', 'requestGathering'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });

  test('没选模型是 unset（提示条才有「选择模型」）；收藏没有了是 gone', async () => {
    const { shell, answer } = shellWith();
    const unset = shell.prompts.gather(7);
    answer(428, { error: '未选择模型' });
    expect(await unset).toEqual({ ok: false, reason: 'unset', message: '未选择模型' });
    const gone = shell.prompts.gathering(7);
    answer(404, { error: '这条收藏没有整理过提示词' });
    expect(await gone).toMatchObject({ ok: false, reason: 'gone' });
  });

  test('这一版画不画提示词：后台说没有这条路就不画，说没写是哪一条就画；没连上是说不准（防：正式版里提前露出来；断线那一下判成没有，再也不出来）', async () => {
    const { shell, sent, answer, offline } = shellWith();
    // 外框没说过后台在不在，桥会一直等它说
    offline();
    for (const [status, shown] of [[404, false], [400, true], [0, null]] as const) {
      const asked = shell.prompts.shown();
      expect(sent.at(-1)).toMatchObject({ method: 'GET', path: '/v1/prompts/gathering' });
      answer(status, { error: '编的' });
      expect(await asked).toBe(shown);
    }
  });
});

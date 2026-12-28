import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseIncoming } from './protocol';
import { parseGathering, parsePrompts, PROMPTS_PATHS } from './promptsProtocol';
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

  test('这一版画不画提示词：后台说没有这条路就不画，给了名单就画；没连上、出错是说不准（防：正式版里提前露出来；断线那一下判成没有，再也不出来）', async () => {
    const { shell, sent, answer, offline } = shellWith();
    // 外框没说过后台在不在，桥会一直等它说
    offline();
    for (const [status, shown] of [[404, false], [200, true], [500, null], [0, null]] as const) {
      const asked = shell.prompts.shown();
      expect(sent.at(-1)).toMatchObject({ method: 'GET', path: '/v1/prompts?ids=' });
      answer(status, status === 200 ? { categories: [], prompts: [], coming: [] } : { error: '编的' });
      expect(await asked).toBe(shown);
    }
  });
});

describe('提示词那一页（提示词第 02 张）', () => {
  const read = (over: object = {}) => parsePrompts({ ...samples.prompts, ...over });

  test('整份名单：读得懂后台写的，没写的是 null、false；还没下下来的只有原网站的地址；拖进来的不是网址', () => {
    const list = read()!, [film, boat] = list.prompts;
    expect(list.categories).toEqual(samples.prompts.categories);
    expect(list).toMatchObject({ stopped: '密钥不正确', unset: true, manual: true });
    expect(read({ stopped: undefined, unset: undefined, manual: undefined })).toMatchObject({ stopped: null, unset: false, manual: false });
    expect(list.coming).toEqual([{ item: 9, phase: 'finding', problem: null }, { item: 7, phase: 'failed', problem: '密钥不正确' }]);
    expect(film).toMatchObject({ id: 5, kind: 'video', model: 'Seedance 2.5', item: 8, handle: 'tester', starred: true });
    expect(film).toMatchObject({ line: null, translation: null, heard: null });
    expect(film!.published).toEqual(new Date('2026-10-22T08:00:00Z'));
    expect(film!.segments.map((one) => film!.text.slice(one.at, one.at + one.length))).toEqual(['0-5s: 纸船漂出港口', '5-10s: 遇见一头纸鲸']);
    const [video, cover, later] = film!.media, written: { url: string; src?: string; frames?: object[] }[] = samples.prompts.prompts[0]!.media;
    expect(video).toMatchObject({ role: 'video', src: written[0]!.src, small: null, width: 1280, height: 720, seconds: 10.5, frames: written[0]!.frames });
    expect(video!.frames.map((one) => one.at)).toEqual([2.5, 7.75]);
    expect(later).toEqual({ role: 'video', src: null, url: written[2]!.url, small: null, width: null, height: null, seconds: null, frames: [] });
    expect(cover).toMatchObject({ role: 'cover', src: 'himind://files/prompt/5/2?v=0f1e2d3c4b5a', width: 1280, height: 720 });
    expect(boat).toMatchObject({ references: -1, item: null, handle: null, published: null, starred: false, heard: 'picture', slots: [{ at: 2, length: 4 }] });
    expect(boat!.media[0]!.small).toEqual({ src: 'himind://files/prompt/3/1.webp?v=a1b2c3d4e5f6', width: 1160, height: 860 });
    const dragged = { ...samples.prompts.prompts[1]!, media: [{ role: 'image', url: 'himind-local:1' }] };
    expect(read({ prompts: [dragged] })!.prompts[0]!.media[0]).toMatchObject({ url: null, src: null, small: null });
  });

  test('有一处读不懂就整个不认', () => {
    const [film] = samples.prompts.prompts;
    for (const bad of [{ kind: 'music' }, { text: null }, { saved: '昨天' }, { slots: [{ at: -1, length: 2 }] }, { media: [{ role: 'poster', url: 'x' }] },
      { media: [{ role: 'video', url: 'x', frames: [{ at: '第二秒', src: 'x' }] }] }]) {
      expect(read({ prompts: [{ ...film, ...bad }] }), JSON.stringify(bad)).toBeNull();
    }
    expect(read({ coming: [{ item: 9, phase: 'done' }] })).toBeNull();
    expect(parsePrompts({ prompts: [], coming: [] })).toBeNull();
  });

  test('发给外框的和样例一样；变了哪几条听得懂', () => {
    const { shell, sent, answer } = shellWith();
    void shell.prompts.list();
    answer(200, samples.prompts);
    void shell.prompts.list([3, 5]);
    void shell.prompts.star(3, true);
    void shell.prompts.retry();
    const mine = sent.filter((one) => PROMPTS_PATHS.includes(String(one.path).split('?')[0]!));
    (['requestPrompts', 'requestSomePrompts', 'starPrompt', 'retryPrompts'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
    expect(parseIncoming(samples.shellToWeb.prompts)).toEqual({ type: 'prompts', ids: [3, 5] });
    expect(parseIncoming({ type: 'prompts', ids: ['3'] })).toBeNull();
  });
});

import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetail } from './detailProtocol';
import { parseItems } from './protocol';
import { createShell, type Transport } from './shell';
import { AUTO_TRANSLATE_PATH, parseAutoTranslate } from './translateProtocol';

const translated = samples.translated as unknown as Record<string, unknown>;

describe('翻译（第 23 张工单）', () => {
  test('翻过的详情读得懂：能翻的、译文、长文没翻的段是 null；不能翻的没有这两项', () => {
    const detail = parseDetail(translated)!;
    expect(detail.root.translatable).toBe(true);
    expect(detail.root.translation).toEqual({ text: '你好，世界', article: null });
    expect(detail.thread[0]!.translation).toEqual({ text: 'https://x.com/i/article/1', article: { title: '标题', blocks: ['第一段', null] }, partial: true });
    // 翻一段换一段：带着翻到几成；读不懂的只少一条进度，不让整条打不开
    expect(detail.progress).toEqual({ done: 21, total: 60, pieces: 4, running: true });
    expect(parseDetail({ ...translated, progress: { done: 'x' } })).not.toHaveProperty('progress');
    // 后台自己翻到这一条（待定第 274 张）：轮到它了、在翻哪几条评论；没翻成的带着原因；读不懂的只少这一句
    expect(detail.auto).toEqual({ phase: 'running', problem: null });
    expect(detail.translating).toEqual(['4']);
    expect(parseDetail({ ...translated, auto: { phase: 'failed', problem: '余额不足' } })!.auto).toEqual({ phase: 'failed', problem: '余额不足' });
    for (const odd of [{ auto: { phase: '?' }, translating: [1] }, { auto: undefined, translating: undefined }]) {
      const read = parseDetail({ ...translated, ...odd });
      expect(read).not.toHaveProperty('auto');
      expect(read).not.toHaveProperty('translating');
    }
    expect(detail.comments[0]!.post.translatable).toBe(true);
    expect(detail.comments[0]!.post.translation).toBeUndefined();
    // 防：没写的读成 translatable: false 那样多出一项（页面照有没有这一项判断出不出「翻译」）
    expect('translatable' in parseDetail(samples.detail)!.root).toBe(false);
  });

  test('写错的整条读不懂', () => {
    const root = translated.root as Record<string, unknown>;
    for (const bad of [{ translatable: false }, { translation: { text: 1 } }, { translation: { text: '', article: { title: '', blocks: [1] } } }]) {
      expect(parseDetail({ ...translated, root: { ...root, ...bad } })).toBeNull();
    }
  });

  test('列表里第一条翻过的标 translated；没写是没翻过', () => {
    const page = samples.page as { items: Record<string, unknown>[] };
    const [one] = parseItems({ items: [{ ...page.items[0], translated: true }] })!;
    expect(one!.translated).toBe(true);
    expect(parseItems({ items: [page.items[0]] })![0]!.translated).toBeUndefined();
  });

  test('自动翻译翻到哪了（待定第 274 张）：读得懂后台写的，没写的是 null，少一个数的整个不认；发的和样例一样，没选模型是 unset', async () => {
    const { until, ...rest } = samples.autoTranslate;
    expect(parseAutoTranslate(samples.autoTranslate)).toEqual({ ...rest, stopped: null, until: new Date(until) });
    const none = { on: false, items: 0, prompts: 0, letters: 0, waiting: 0, filling: 0, failed: 0 };
    expect(parseAutoTranslate(none)).toEqual({ ...none, stopped: null, held: null, until: null });
    for (const bad of [null, {}, { ...none, on: 1 }, { ...none, letters: -1 }, { ...none, failed: undefined }]) expect(parseAutoTranslate(bad)).toBeNull();

    const sent: { id: number; path?: string }[] = [];
    let receive: (raw: unknown) => void = () => {};
    const shell = createShell({ post: (message) => void sent.push(message as unknown as { id: number }), listen: (handler) => void (receive = handler) });
    void shell.autoTranslate.read();
    const filling = shell.autoTranslate.act('fill');
    const mine = sent.filter((one) => one.path === AUTO_TRANSLATE_PATH);
    (['requestAutoTranslate', 'fillTranslations'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
    receive({ type: 'response', id: mine[1]!.id, status: 428, body: { error: '尚未选择翻译模型' } });
    expect(await filling).toEqual({ ok: false, reason: 'unset', message: '尚未选择翻译模型' });
  });

  test('发的和样例一样；回 428 读成「还没选模型」，别的没成照常', async () => {
    const sent: unknown[] = [];
    let receive: (raw: unknown) => void = () => {};
    const transport: Transport = { post: (message) => sent.push(message), listen: (handler) => void (receive = handler) };
    const shell = createShell(transport);
    const asking = shell.translate(7, 'main');
    const request = sent.at(-1) as { id: number; body: string };
    expect({ ...request, id: 43 }).toEqual(samples.webToShell.translate);
    receive({ type: 'response', id: request.id, status: 428, body: { error: '还没选外文翻译用的模型' } });
    expect(await asking).toEqual({ ok: false, reason: 'unset', message: '还没选外文翻译用的模型' });
    const failing = shell.translate(7, '4');
    receive({ type: 'response', id: (sent.at(-1) as { id: number }).id, status: 502, body: { error: '模型那边没开着' } });
    expect(await failing).toEqual({ ok: false, reason: 'failed', message: '模型那边没开着' });
    const done = shell.translate(7, 'main');
    receive({ type: 'response', id: (sent.at(-1) as { id: number }).id, status: 200, body: translated });
    const result = await done;
    expect(result.ok && result.value.root.translation?.text).toBe('你好，世界');
  });
});

import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetail } from './detailProtocol';
import { parseItems } from './protocol';
import { createShell, type Transport } from './shell';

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

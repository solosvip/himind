import { describe, expect, it } from 'vitest';
import sample from '../../../../../app/Tests/Samples/knowledge/extract.json';
import itemSample from '../../../../../app/Tests/Samples/knowledge/item.json';
import { grown, heard, jobs, plan, started, tried } from './extract';

describe('拆解的消息：后台给的样例都读得懂', () => {
  it('打开小窗：先照默认勾、还在想；想好了带一句为什么；开不了始写清为什么', () => {
    const [first, second, third] = sample.plan.map((one) => plan(one)!);
    expect(first).toMatchObject({ checked: ['d0000000001'], thinking: true, why: null, cannot: null, split: [] });
    expect(second).toMatchObject({ thinking: false, why: '讲了能照做的步骤', split: [{ direction: 'd0000000001', entries: 3 }] });
    expect(second!.note).toContain('还没转成文字');
    expect(third!.cannot).toContain('未选择模型');
  });

  it('开始和进度：排着的带前面几件和为什么在等，拆好的带没拆出、没拆成、扔掉的', () => {
    expect(started(sample.started)!.jobs).toEqual([{ id: 'j0000000012', key: 'x/123' }]);
    const [splitting, queued, done, failed] = jobs(sample.jobs)!.jobs;
    expect(splitting).toMatchObject({ state: 'splitting', doing: 'd0000000002', made: [{ direction: 'd0000000001', entries: 3 }], ahead: 0 });
    expect(queued).toMatchObject({ state: 'queued', ahead: 1, waits: '模型繁忙，稍后自动继续', made: [] });
    expect(done!.nothing).toEqual([{ direction: 'd0000000001', why: '只是打招呼' }]);
    expect(done!.missed[0]).toMatchObject({ heard: true });
    expect(done!.dropped[0]).toMatchObject({ text: '冷水泡一夜' });
    expect(done).toMatchObject({ unseen: 2, unheard: 1, grew: [], waiting: null });
    expect(failed).toMatchObject({ state: 'failed', why: '密钥不对' });
  });

  it('一条收藏拆出了什么：几份条目、长进哪几个主题、待归类几句', () => {
    const read = grown(itemSample)!;
    expect(read.entries).toHaveLength(itemSample.entries.length);
    expect(read.entries[0]).toMatchObject({ id: 'e0000000004', direction: { name: '知识点' } });
    expect(read.none[0]).toMatchObject({ why: '没有能直接拿去用的提示词' });
    expect(read.topics.map((one) => one.name)).toContain('手冲发酸怎么调');
    expect(read.waiting).toBe(2);
  });

  it('AI 的原话、试跑的四种回话', () => {
    expect(heard(sample.heard)!.text).toContain('我来看看');
    const [running, done, nothing, failed] = sample.tried.map((one) => tried(one)!);
    expect(running).toMatchObject({ state: 'running', entries: [] });
    expect(done!.entries[0]).toMatchObject({ title: '磨粗细看滴得快慢', claims: [] });
    expect(done!.dropped[0]).toMatchObject({ direction: null });
    expect(nothing).toMatchObject({ state: 'done', entries: [], none: '只是打招呼' });
    expect(failed).toMatchObject({ state: 'failed', why: '无法识别 AI 的回复' });
  });
});

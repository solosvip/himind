import { describe, expect, it } from 'vitest';
import sample from '../../../../../app/Tests/Samples/knowledge/extract.json';
import itemSample from '../../../../../app/Tests/Samples/knowledge/item.json';
import { grown, heard, jobs, plan, started, tried } from './extract';

describe('拆解的消息：后台给的样例都读得懂', () => {
  it('打开小窗：先照默认勾、还在想；想好了带一句为什么；开不了始写清为什么', () => {
    const [first, second, third] = sample.plan.map((one) => plan(one)!);
    expect(first).toMatchObject({ checked: ['d0000000001'], thinking: true, why: null, cannot: null, split: [] });
    expect(second).toMatchObject({ thinking: false, why: '讲了能照做的步骤', split: [{ direction: 'd0000000001', entries: 1, says: 9 }] });
    expect(second!.note).toContain('还没转成文字');
    expect(third!.cannot).toContain('未选择模型');
  });

  it('开始和进度：排着的带前面几件和为什么在等，拆好的带没拆出、没拆成、扔掉的', () => {
    expect(started(sample.started)!.jobs).toEqual([{ id: 'j0000000012', key: 'x/123' }]);
    const [splitting, queued, done, failed] = jobs(sample.jobs)!.jobs;
    expect(splitting).toMatchObject({ state: 'splitting', doing: 'd0000000002', made: [{ direction: 'd0000000001', entries: 1, says: 9 }], ahead: 0 });
    expect(queued).toMatchObject({ state: 'queued', ahead: 1, waits: '模型繁忙，稍后自动继续', made: [] });
    expect(done!.nothing).toEqual([{ direction: 'd0000000001', why: '只是打招呼' }]);
    expect(done!.missed[0]).toMatchObject({ heard: true });
    expect(done!.dropped[0]).toMatchObject({ text: '冷水泡一夜' });
    expect(done).toMatchObject({ unseen: 2, unheard: 1, grew: [], waiting: null });
    expect(failed).toMatchObject({ state: 'failed', why: '密钥不对' });
  });

  it('归入知识树：正在归的什么都不等，没轮到的说在等什么，停住的说为什么；归完的带长进哪几个主题、没归成的几份', () => {
    const [placing, writing, stuck, grew, later, over] = jobs(sample.jobs)!.jobs.slice(4);
    expect(placing).toMatchObject({ state: 'settling', waits: null, why: null, grew: [], unplaced: null });
    expect(writing).toMatchObject({ state: 'settling', waits: '已归入知识树，等待更新正文', grew: [{ topic: { name: '手冲发酸怎么调' }, did: '增加来源' }] });
    expect(stuck).toMatchObject({ state: 'settling', why: '所选模型的账户余额不足' });
    expect(grew!.grew.map((one) => one.topic.name)).toEqual(['手冲发酸怎么调', '磨豆机怎么选']);
    expect(grew!.waiting).toBe(2);
    expect(grew!.made).toEqual([{ direction: 'd0000000001', entries: 1, says: 6 }]);
    expect(later!.unplaced).toEqual({ entries: 1, why: '无法识别 AI 的回复', until: '2026-12-20T03:04:00Z' });
    expect(over!.unplaced).toMatchObject({ entries: 2, until: null });
  });

  it('一条收藏拆出了什么：几份条目、长进哪几个主题、待归类几句', () => {
    const read = grown(itemSample)!;
    expect(read.entries).toHaveLength(itemSample.entries.length);
    expect(read.entries.map((one) => one.direction.name)).toEqual(['知识点', '配方', '写作方法', '工具', '选题']);
    expect(read.entries.map((one) => one.direction.onTree)).toEqual([true, false, false, false, false]);
    expect(read.none[0]).toMatchObject({ why: '没有能直接拿去用的提示词' });
    expect(read.topics.map((one) => [one.name, one.claims])).toEqual([['手冲发酸怎么调', 2], ['闷蒸要不要做', 1]]);
    expect(read).toMatchObject({ waiting: 2, verdict: '大体可信' });
    // 没查证过的没有总评
    const { verdict: _verdict, ...unchecked } = itemSample;
    expect(grown(unchecked)!.verdict).toBeNull();
  });

  it('拆出的每一句：长上去的写着在哪个主题、站不站得住；没长上去的写着为什么，自己移除的没有（防：一句读不懂，整块小面板空着）', () => {
    const { says, topics } = grown(itemSample)!;
    const named = new Map(topics.map((one) => [one.id, one.name]));
    expect(says.map((one) => [one.state, one.topic && named.get(one.topic), one.mark, one.why])).toEqual([
      ['settled', '手冲发酸怎么调', 'single', null], ['settled', '手冲发酸怎么调', 'confirmed', null], ['settled', '闷蒸要不要做', 'missing', null],
      ['skipped', null, null, '只是自家的定价，照着做不了什么'], ['skipped', null, null, null],
      ['waiting', null, null, null], ['waiting', null, null, null], ['pending', null, null, null],
    ]);
    expect(says.flatMap((one) => one.waiting ?? [])).toEqual(['w0000000003', 'w0000000004']);
    const { says: _says, ...bare } = itemSample;
    expect(grown(bare)!.says).toEqual([]);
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

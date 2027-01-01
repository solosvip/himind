import { describe, expect, it } from 'vitest';
import branchSample from '../../../../../app/Tests/Samples/knowledge/branch.json';
import changesSample from '../../../../../app/Tests/Samples/knowledge/changes.json';
import directionsSample from '../../../../../app/Tests/Samples/knowledge/directions.json';
import entriesSample from '../../../../../app/Tests/Samples/knowledge/entries.json';
import entrySample from '../../../../../app/Tests/Samples/knowledge/entry.json';
import findSample from '../../../../../app/Tests/Samples/knowledge/find.json';
import originalSample from '../../../../../app/Tests/Samples/knowledge/original.json';
import topicSample from '../../../../../app/Tests/Samples/knowledge/topic.json';
import topicsSample from '../../../../../app/Tests/Samples/knowledge/topics.json';
import treeSample from '../../../../../app/Tests/Samples/knowledge/tree.json';
import { changed } from './change';
import { directions, entries, entry } from './entry';
import { found } from './find';
import { original } from './original';
import { count, list, maybe, record, text } from './reader';
import { topic } from './topic';
import { branch, topics, tree } from './tree';

describe('知识库的消息：后台给的样例都读得懂', () => {
  it('整棵树：主干、分支、下级分支、主题一层套一层', () => {
    const read = tree(treeSample)!;
    expect(read.trunks.map((trunk) => trunk.name)).toContain('咖啡');
    const coffee = read.trunks.find((trunk) => trunk.name === '咖啡')!;
    expect(coffee.children[0]).toMatchObject({ kind: 'branch', name: '冲煮' });
    const twig = coffee.children[0]!.children[0]!;
    expect(twig.topicList!.map((one) => one.name)).toContain('手冲发酸怎么调');
    // 每个主题从哪几组点来，加起来就是它的几条收藏
    for (const one of twig.topicList!) expect(one.heaps.reduce((sum, [, many]) => sum + many, 0)).toBe(one.items);
    expect(read.river.heaps.length).toBeGreaterThan(0);
  });

  it('主题太多时不挂主题：和「一个都没有」分得开', () => {
    const many = structuredClone(treeSample) as { trunks: Record<string, unknown>[] };
    delete many.trunks[0]!.list;
    const read = tree(many)!;
    expect(read.trunks[0]!.topicList).toBeNull();
    expect(read.trunks[1]!.topicList).toEqual(expect.any(Array));
  });

  it('一层的页、一段一段的主题', () => {
    const page = branch(branchSample)!;
    expect(page.path.map((one) => one.name)).toEqual(['咖啡']);
    expect(page.groups[0]!.rows[0]).toMatchObject({ name: '手冲发酸怎么调', starred: true });
    // 还没写的主题没有那一句话
    expect(page.groups[1]!.rows[0]!.line).toBeNull();
    expect(topics(topicsSample)).toMatchObject({ total: 3, offset: 2 });
  });

  it('主题页：段落里引到的每一句说法，这一页都有', () => {
    const read = topic(topicSample)!;
    const known = new Set(read.claims.map((claim) => claim.id));
    const cited = read.paragraphs.flatMap((one) => [...one.text.matchAll(/\[\^([^\]\s]+)\]/g)].map((found) => found[1]!));
    expect(cited.length).toBeGreaterThan(0);
    for (const id of cited) expect(known).toContain(id);
    // 每一处来源都点得回那条收藏
    const sources = new Set(read.sources.map((one) => one.key));
    for (const claim of read.claims) for (const support of claim.supports) expect(sources).toContain(support.item);
  });

  it('主题页：查过的写着是出处还是第三方、叫什么；原来那句差在哪；每条收藏能信多少。以前查的没有这几样，照样读得懂', () => {
    const read = topic(topicSample)!;
    const checked = read.claims.flatMap((claim) => claim.checked);
    expect(checked.map((one) => [one.role, one.name])).toEqual([['third', '冲煮协会'], [null, null], ['origin', '味道手册'], ['origin', '味道手册']]);
    const faults = read.claims.flatMap((claim) => claim.supports).filter((one) => one.fault);
    expect(faults.map((one) => [one.fault, one.note])).toEqual([['missing', '只试了浅烘的豆子，深烘的没试'], ['wrong', '盐压的是苦味，去不了酸']]);
    expect(read.verdicts.map((one) => [one.item, one.text])).toEqual([['youtube/sample00001', '大体可信'], ['xhs/6900000000000000000000a1', '别照做']]);
    const { verdicts: _verdicts, ...old } = topicSample;
    expect(topic(old)!.verdicts).toEqual([]);
  });

  it('主题页：能直接用的一组一组列着，写着当场拿得走的是什么；一个都没有时后台不写这一栏，读成空的（防：整页打不开）', () => {
    const handy = (take: object | null) => Object.entries(take ?? {}).find(([, value]) => value)?.[0] ?? null;
    const says = topic(topicSample)!.uses.map((one) => [one.direction.name, one.use, one.rows.map((row) => [row.title, handy(row.take)])]);
    expect(says).toEqual([
      ['写作方法', 'read', [['一张表撑起一篇', 'text']]],
      ['工具', 'open', [['冲煮计时小程序', 'url'], ['带温控的手冲壶', null]]],
      ['选题', 'pick', [['上班前五分钟，冲得好一杯吗', null]]],
    ]);
    const { uses: _uses, ...bare } = topicSample;
    expect(topic(bare)!.uses).toEqual([]);
  });

  it('和助手一起整理出来的一页：带着的原图、这一回的选择、又有几条相关的、外文原话的中文意思；别的页没有这几样，读成空的（防：旧的页打不开）', () => {
    const read = topic(topicSample)!, [one] = read.together;
    expect(read.shots.map(({ film, width }) => [film !== null, width])).toEqual([[false, 600], [true, 1280]]);
    expect(one).toMatchObject({ turn: 'k3', item: 'x/9000000000000000101', makes: '做法', said: '我用的是浅烘的豆子', passed: ['给朋友讲怎么选壶'] });
    expect(one!.picked.map((row) => row.advised)).toEqual([true, false]);
    expect(one!.left.map((row) => row.why)).toEqual(['说法站不住', '']);
    expect(read.more).toEqual([104, 105]);
    const quotes = read.claims.flatMap((claim) => claim.supports).flatMap((support) => support.quotes);
    expect(quotes.filter((quote) => quote.zh).map((quote) => quote.zh)).toEqual(['低于九十二度，这一桌浅烘的每一杯都发酸']);
    const { shots: _shots, together: _together, more: _more, ...old } = topicSample;
    expect(topic(old)).toMatchObject({ shots: [], together: [], more: [] });
  });

  it('一条收藏的原文：查过的几句给的位置，正好是他的原话；找不到的没有位置（防：两边数字数的办法不一样，前面有个表情后面全歪）', () => {
    const read = original(originalSample)!;
    const said = read.notes.map((note) => note.at.map(({ block, from, to }) => read.text![block]!.slice(from, to)));
    expect(said).toEqual(read.notes.map((note) => (note.at.length ? note.quotes : [])));
    expect(read.notes.map((note) => note.mark)).toEqual(['confirmed', 'single', 'disputed', 'opinion', 'outdated']);
    expect(read.notes.at(-1)).toMatchObject({ unused: '和闷蒸没有关系', at: [], topic: { name: '闷蒸要不要做' } });
    expect(read.entries.map((one) => [one.verdict, one.onTree])).toEqual([['大体可信', true], [null, false]]);
    // 彻底删掉的没有原文，也没有小图
    const { text: _text, media: _media, ...gone } = originalSample;
    expect(original(gone)).toMatchObject({ text: null, media: [] });
  });

  it('在知识库里找：找到的、模型还没起好先回的、比较接近的、只按字找的，四种都读得懂', () => {
    const read = found(findSample.found)!;
    expect(read.topics.map((one) => [one.name, one.line])).toEqual([['手冲发酸怎么调', '先磨细，再提水温，一次只动一样'], ['闷蒸要不要做', null]]);
    expect(read.claims[0]).toMatchObject({ mark: 'confirmed', topic: { name: '手冲发酸怎么调' } });
    expect(read.claims.map(({ struck }) => [struck?.state, struck?.now?.id]))
      .toEqual([[undefined, undefined], ['changed', 'sr6w3ka0001'], ['ended', undefined]]);
    expect(read.entries[0]!.direction.name).toBe('知识点');
    expect(read).toMatchObject({ thinking: false, wordsOnly: false, near: false, paused: null });
    expect(found(findSample.early)).toMatchObject({ thinking: true, paused: '转写', topics: [] });
    expect(found(findSample.near)).toMatchObject({ near: true, topics: [{ name: '闷蒸要不要做' }] });
    expect(found(findSample.words_only)).toMatchObject({ thinking: false, wordsOnly: true, near: false });
  });

  it('拆解方向、一个方向的条目、条目的页都读得懂；选题带着写没写过、哪天标的、发在哪、日子过没过（防：读不出来，写过的又列在未写里）', () => {
    const counted = directions(directionsSample)!.directions.filter((one) => one.ideas);
    expect(counted.map((one) => [one.name, one.use, one.ideas])).toEqual([['选题', 'pick', { unwritten: 2, written: 1, passed: 0 }]]);
    const ideas = Object.values(entriesSample.by_direction).flatMap((one) => entries(one)!.rows.flatMap((row) => row.idea ?? []));
    const written = { state: 'written', at: '2026-12-19T13:20:00Z', url: 'https://mp.weixin.qq.com/s/sample-grinder', due: null, late: null };
    expect(ideas).toEqual([
      { state: 'unwritten', at: null, url: null, due: '2026-12-18', late: true },
      { state: 'unwritten', at: null, url: null, due: null, late: null },
      written,
    ]);
    expect(Object.values(entrySample.by_id).flatMap((one) => entry(one)!.idea ?? [])).toEqual([written]);
  });

  it('长在知识树上的那一样：方向、条目、主题页的依据上都写着，没写的算不是（防：点它的来源，打开一页已经拿掉的列表）', () => {
    const read = directions(directionsSample)!.directions;
    expect(read.filter((one) => one.onTree).map((one) => [one.name, one.label])).toEqual([['知识点', '长到知识树']]);
    expect(read.filter((one) => !one.onTree && one.label)).toEqual([]);
    const pages = Object.values(entriesSample.by_direction).map((one) => entries(one)!.direction);
    expect(pages.filter((one) => one.onTree).map((one) => one.name)).toEqual(['知识点']);
    const supports = (sample: object) => topic(sample)!.claims.flatMap((claim) => claim.supports.map((one) => one.onTree));
    expect(new Set(supports(topicSample))).toEqual(new Set([true]));
    const bare = topicSample.claims.map((claim) => ({ ...claim, supports: claim.supports.map(({ on_tree: _onTree, ...support }) => support) }));
    expect(new Set(supports({ ...topicSample, claims: bare }))).toEqual(new Set([false]));
  });

  it('条目里的一句和树上那一句是什么关系，三种都读得懂（防：有一句是「补充」，整页打不开）', () => {
    const sample = Object.values(entrySample.by_id).find((one) => one.claims.some((claim) => 'settled' in claim))!;
    const relations = ['same', 'adds', 'against'];
    const turned = relations.map((relation) => ({
      ...sample, claims: sample.claims.map((claim) => ('settled' in claim ? { ...claim, settled: { claim: 'k1', relation } } : claim)),
    }));
    expect(turned.map((one) => entry(one)?.claims.flatMap((claim) => claim.settled?.relation ?? [])[0])).toEqual(relations);
  });

  it('改一样东西的回话：每一种都读得懂（防：改成了却当没改成，字退回去）', () => {
    for (const one of changesSample.cases) expect(changed(one.reply), one.name).toBeDefined();
  });
});

describe('照样子读', () => {
  const cup = record({ name: text, madeAt: maybe(text), sizes: list(count) });

  it('线上的下划线换成驼峰，没写的是 null', () => {
    expect(cup({ name: '手冲壶', made_at: '2026', sizes: [1, 2] })).toEqual({ name: '手冲壶', madeAt: '2026', sizes: [1, 2] });
    expect(cup({ name: '手冲壶', sizes: [] })).toEqual({ name: '手冲壶', madeAt: null, sizes: [] });
  });

  it('一处读不懂，整个算读不懂，不半截显示', () => {
    expect(cup({ name: '手冲壶', sizes: [1, '两个'] })).toBeUndefined();
    expect(cup({ name: '手冲壶', made_at: 7, sizes: [] })).toBeUndefined();
    expect(tree({ ...treeSample, trunks: [{ id: 'n1' }] })).toBeUndefined();
  });

  it('后台多给了几样，照样读得懂', () => {
    expect(cup({ name: '手冲壶', sizes: [], color: '黑' })).toEqual({ name: '手冲壶', madeAt: null, sizes: [] });
  });
});

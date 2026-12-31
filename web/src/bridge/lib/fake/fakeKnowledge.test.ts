import { describe, expect, it } from 'vitest';
import { changed } from '../knowledge/change';
import { directions, entries } from '../knowledge/entry';
import { found } from '../knowledge/find';
import { recent, waiting } from '../knowledge/records';
import { branch, tree } from '../knowledge/tree';
import { answerFind } from './fakeFind';
import { answerKnowledge, fakeTree } from './fakeKnowledge';
import { TOPICS } from './fakeLibraryWords';
import { topicNamed } from './fakeKnowledgeNames';

describe('假外框的知识树', () => {
  const answer = answerKnowledge('GET', '/v1/knowledge/tree')!;
  const read = tree(answer.body)!;

  it('和后台回的是同一个样子，页面读得懂', () => {
    expect(read).toBeDefined();
    expect(read.trunks).toHaveLength(4);
    expect(read.totals.topics).toBeGreaterThan(50);
  });

  it('数目对得上：每一处是底下加起来的，几组点合起来是全部', () => {
    const sum = (values: number[]) => values.reduce((a, b) => a + b, 0);
    for (const trunk of read.trunks) {
      expect(trunk.topics).toBe(sum(trunk.children.map((child) => child.topics)) + (trunk.topicList?.length ?? 0));
    }
    expect(sum(read.river.heaps.map((heap) => heap.items))).toBe(read.totals.items);
  });

  it('每次要都是同一棵', () => {
    expect(answerKnowledge('GET', '/v1/knowledge/tree')).toEqual(answer);
  });

  it('一层的页：页面读得懂，每组的数和树上对得上；没有的号说不在了', () => {
    const trunk = read.trunks[0]!;
    const page = branch(answerKnowledge('GET', '/v1/knowledge/branch', new URLSearchParams(`id=${trunk.id}&rows=200`))!.body)!;
    expect(page.node.name).toBe(trunk.name);
    expect(page.groups.map((group) => group.node.name)).toEqual(trunk.children.map((child) => child.name));
    expect(page.groups.reduce((sum, group) => sum + group.topics, 0)).toBe(trunk.topics);
    expect(page.groups.every((group) => group.rows.length === group.topics)).toBe(true);
    expect(answerKnowledge('GET', '/v1/knowledge/branch', new URLSearchParams('id=n9999999999'))!.status).toBe(404);
  });

  it('换着看的两棵：八根主干三十六个分支；六十个主题带名字，三千个只给数、分下级分支', () => {
    const shape = (kind: 'big' | 'huge') => {
      const made = tree(fakeTree(kind))!;
      return { made, branches: made.trunks.flatMap((trunk) => trunk.children) };
    };
    const big = shape('big');
    expect([big.made.trunks.length, big.branches.length, big.made.totals.topics]).toEqual([8, 36, 60]);
    expect(big.branches.every((branch) => branch.topicList!.length === branch.topics)).toBe(true);
    const huge = shape('huge');
    expect([huge.made.trunks.length, huge.branches.length, huge.made.totals.topics]).toEqual([8, 36, 3000]);
    expect(huge.branches.every((branch) => branch.topicList === null && branch.children.length === 3)).toBe(true);
    expect(huge.made.river.flows.length).toBeGreaterThan(36);
  });

  it('每根主干都没有分支的那棵：十四根，主题全直接挂着，最少的一根只有一个；每根从哪几组点来的也给', () => {
    const made = tree(fakeTree('bare'))!;
    expect(made.trunks).toHaveLength(14);
    expect(made.trunks.every((trunk) => !trunk.children.length && trunk.topicList!.length === trunk.topics)).toBe(true);
    expect(Math.min(...made.trunks.map((trunk) => trunk.topics))).toBe(1);
    expect(new Set(made.river.flows.map((flow) => flow.node))).toEqual(new Set(made.trunks.map((trunk) => trunk.id)));
  });

  it('一页三百行的那棵：走进那根主干，六十处、每处五个全列着', () => {
    const [trunk] = tree(fakeTree('long'))!.trunks;
    expect(trunk!.children).toHaveLength(60);
    expect(trunk!.topics).toBe(300);
    expect(new Set(trunk!.children.flatMap((child) => child.topicList!.map((topic) => topic.name))).size).toBe(300);
  });

  it('别的路不接', () => {
    expect(answerKnowledge('GET', '/v1/knowledge/extract')).toBeNull();
    expect(answerKnowledge('GET', '/v1/knowledge/search')).toBeNull();
    expect(answerKnowledge('PUT', '/v1/knowledge/tree')).toBeNull();
  });
});

/** 一份数据里带着号和名字的，一样一个。待归类的一摞用的是头一页的号、写的是那一处的名字，它自己不算 */
function namesIn(value: unknown, into = new Map<string, Set<string>>()): Map<string, Set<string>> {
  if (Array.isArray(value)) for (const one of value) namesIn(one, into);
  else if (value && typeof value === 'object') {
    const { id, name, title } = value as Record<string, unknown>;
    const called = name ?? title;
    if (typeof id === 'string' && typeof called === 'string' && !('pages' in value)) into.set(id, (into.get(id) ?? new Set()).add(called));
    for (const one of Object.values(value)) namesIn(one, into);
  }
  return into;
}

describe('几份编的数据对得上', () => {
  const ask = (path: string, query = '') => answerKnowledge('GET', `/v1/knowledge/${path}`, new URLSearchParams(query))?.body;
  const find = async (query: string) => (await answerFind('GET', '/v1/knowledge/find', new URLSearchParams(query))!).body;
  const samples = import.meta.glob('../../../../../app/Tests/Samples/knowledge/*.json', { eager: true, import: 'default' });

  it('同一个号到处是同一个名字：树、待归类、最近更新、条目、找到的、样例（防：点「手冲发酸怎么调」到了「粉水比从几开始」）', async () => {
    const all = [
      ...Object.values(samples), fakeTree('usual', true), ask('waiting'), ask('recent'), TOPICS.map(topicNamed),
      ...['d0000000001', 'd0000000002', 'd0000000005'].map((id) => ask('entries', `direction=${id}`)),
      ...(await Promise.all(['q=手冲发酸', 'q=豆子', 'q=浇水&words=1'].map(find))),
    ];
    expect(Object.keys(samples).length).toBeGreaterThan(5);
    const twice = [...namesIn(all)].filter(([, names]) => names.size > 1);
    expect(twice.map(([id, names]) => [id, ...names])).toEqual([]);
  });

  it('提到的主题树上都有、条目都点得开（防：点进去是「找不到这个条目」）', async () => {
    const known = namesIn(fakeTree('usual', true));
    const rows = recent(ask('recent'))!.rows;
    const near = waiting(ask('waiting'))!.rows.flatMap((one) => one.near);
    const answers = await Promise.all(['q=手冲发酸', 'q=豆子'].map(async (q) => found(await find(q))!));
    const topics = [
      ...rows.flatMap((row) => row.did.map((step) => step.topic)), ...near,
      ...answers.flatMap((one) => [...one.topics, ...one.claims.map((claim) => claim.topic)]),
    ];
    for (const topic of [...topics, ...TOPICS.map(topicNamed)]) expect(known.get(topic.id), topic.id).toEqual(new Set([topic.name]));
    const entries = [...rows.flatMap((row) => row.entry ?? []), ...answers.flatMap((one) => one.entries)];
    expect(entries.length).toBeGreaterThan(5);
    for (const { id, title } of entries) expect(ask('entry', `id=${id}`), id).toMatchObject({ id, title });
  });
});

describe('编的选题', () => {
  const of = 'direction=d0000000004&limit=200';
  const list = (state = '') => entries(answerKnowledge('GET', '/v1/knowledge/entries', new URLSearchParams(`${of}${state && `&state=${state}`}`))!.body)!;
  const three = () => ['unwritten', 'written', 'passed'].map((state) => list(state).total);
  const said: number[] = [];
  const change = (want: object) => answerKnowledge('POST', '/v1/knowledge/change', undefined, [], JSON.stringify(want), () => said.push(1))!;

  it('三种加起来是全部，和左栏的数一样；日子过了的排在未写的最后（防：页面照一份自己对不上的假数据查）', () => {
    expect(three()).toEqual([18, 4, 2]);
    expect(list().total).toBe(24);
    const counted = directions(answerKnowledge('GET', '/v1/knowledge/directions')!.body)!.directions.find((one) => one.ideas)!;
    expect(Object.values(counted.ideas!)).toEqual(three());
    expect(list('unwritten').rows.map((row) => !!row.idea!.late)).toEqual([...Array(16).fill(false), true, true]);
  });

  it('标成已写：从未写里出去，排到已写的头一条，说一声变了；撤销了回原处；网址写错的不收（防：假的那份标了不动，页面检查查不出毛病）', () => {
    const { id } = list('unwritten').rows[2]!;
    const done = changed(change({ op: 'status', id, state: 'written', url: 'example.com/mine' }).body)!;
    expect(list('written').rows[0]).toMatchObject({ id, idea: { state: 'written', url: 'https://example.com/mine' } });
    expect([three(), said.length]).toEqual([[17, 5, 2], 1]);
    change({ op: 'undo', turn: done.turn });
    expect([three(), list('unwritten').rows[2]!.id, said.length]).toEqual([[18, 4, 2], id, 2]);
    expect(change({ op: 'status', id, state: 'written', url: '还没发' })).toMatchObject({ status: 400, body: { error: '这不是一个网址' } });
    expect(three()).toEqual([18, 4, 2]);
  });
});

describe('在知识库里找', () => {
  const find = async (query: string) => found((await answerFind('GET', '/v1/knowledge/find', new URLSearchParams(query))!).body)!;

  it('按字只有写着这几个字的；按含义再带上同一处的别的几个主题和它们的说法', async () => {
    const [words, meant] = await Promise.all([find('q=手冲发酸&words=1'), find('q=手冲发酸')]);
    expect(words).toMatchObject({ wordsOnly: true, thinking: false });
    expect(words.topics[0]!.name).toBe('手冲发酸怎么调');
    expect(meant.topics.map((one) => one.name)).toEqual(expect.arrayContaining(['水温多少合适', '闷蒸要不要做']));
    expect(meant.topics.slice(0, words.topics.length)).toEqual(words.topics);
    expect(meant.claims.length).toBeGreaterThan(words.claims.length);
    expect(meant.topics[0]!.path.map((one) => one.name)).toEqual(['咖啡', '冲煮', '手冲']);
  });

  it('谁都没写的一句话：三串都是空的；别的路不接', async () => {
    expect(await find('q=月球旅行')).toMatchObject({ topics: [], claims: [], entries: [] });
    expect(answerFind('GET', '/v1/knowledge/tree', new URLSearchParams())).toBeNull();
  });
});

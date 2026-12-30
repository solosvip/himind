import { describe, expect, it } from 'vitest';
import type { FoundClaim, FoundTopic, Ref, TreeNode } from '../../bridge';
import { chainOf, groupsOf, MOST, struckNote } from './groups';

const ref = (id: string, name = id): Ref => ({ id, name });
const topic = (id: string, path: Ref[] = [], line: string | null = null): FoundTopic => ({ id, name: `主题${id}`, line, path });
const claim = (id: string, about: string): FoundClaim => ({ id, text: `说法${id}`, mark: 'single', topic: { id: about, name: `主题${about}` }, struck: null });
const struck = (id: string, about: string, now: string | null, state: 'ended' | 'changed' = 'changed'): FoundClaim =>
  ({ ...claim(id, about), struck: { state, until: null, why: '新的说了', now: now ? claim(now, about) : null, over: null } });
const node = (id: string, children: TreeNode[], topics: string[] | null = []): TreeNode => ({
  id, kind: 'branch', name: `层${id}`, takes: null, excludes: null, topics: 0, items: 0, updatedAt: null, children,
  topicList: topics && topics.map((one) => ({ id: one, name: `主题${one}`, items: 1, facets: 1, written: true, updatedAt: '2026-12-20T00:00:00Z', heaps: [] })),
});

describe('找到的排成一组一组', () => {
  it('先照找到的主题，再接只有说法对上的；它挂在哪，从树上看', () => {
    const trunks = [node('t1', [node('t2', [], ['c'])])];
    const groups = groupsOf({ topics: [topic('b', [ref('t1')]), topic('a')], claims: [claim('1', 'c'), claim('2', 'a')] }, trunks);
    expect(groups.map((one) => one.id)).toEqual(['b', 'a', 'c']);
    expect(groups[2]!.path).toEqual([ref('t1', '层t1'), ref('t2', '层t2')]);
    expect(groups.map((one) => one.says.map((said) => said.id))).toEqual([[], ['2'], ['1']]);
  });

  it('最多六个主题、一个主题最多三句，先后照后台给的（防：一句话找出几十组，要翻很久）', () => {
    const topics = Array.from({ length: 9 }, (_, i) => topic(String(i)));
    const claims = Array.from({ length: 7 }, (_, i) => claim(String(i), '0'));
    const groups = groupsOf({ topics, claims }, []);
    expect(groups).toHaveLength(MOST.groups);
    expect(groups[0]!.says.map((one) => one.id)).toEqual(['0', '1', '2']);
  });

  it('同一个主题对上好几句，只出一组；树上只给数、没列名字时位置是空的（防：重复、报错）', () => {
    const groups = groupsOf({ topics: [], claims: [claim('1', 'c'), claim('2', 'c')] }, [node('t1', [], null)]);
    expect(groups.map((one) => [one.id, one.path.length, one.says.length])).toEqual([['c', 0, 2]]);
  });

  it('不算数了的排在还算数的后面；换成的那句就在旁边的不再写一遍，没有换成别的写怎么不算数的（防：把旧的当成现在的看）', () => {
    const says = groupsOf({ topics: [], claims: [struck('1', 'c', '3'), claim('2', 'c'), claim('3', 'c')] }, [])[0]!.says;
    expect(says.map((one) => one.id)).toEqual(['2', '3', '1']);
    expect([struckNote(says[2]!, says), struckNote(says[2]!, []), struckNote(says[0]!, says)]).toEqual([null, '现在：说法3', null]);
    expect([struckNote(struck('4', 'c', '3', 'ended'), []), struckNote(struck('5', 'c', null), [])]).toEqual(['已过时：新的说了', '已改变：新的说了']);
  });

  it('树上照它自己、上一层、主干的先后去找（防：线从主干上引出来）', () => {
    expect(chainOf({ id: 'n', path: [ref('trunk'), ref('branch')] })).toEqual(['n', 'branch', 'trunk']);
  });
});

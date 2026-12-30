import { describe, expect, it } from 'vitest';
import type { TreeNode, Update } from '../../bridge';
import { broughtBy, byTopic, chains, movable, titleOf } from './recent';

const node = (id: string, name: string, children: TreeNode[] = []) => ({ id, name, children }) as unknown as TreeNode;
const trunks = [node('t1', '咖啡', [node('b1', '冲煮', [node('w1', '手冲')])]), node('t2', '种花', [node('b2', '冲煮')])];
const step = (what: string, id: string, ...path: string[]) => ({ what, text: '补充「水温」', topic: { id, name: id, path } });
const update = (over: Partial<Update>): Update => ({ did: [], entry: undefined, item: undefined, undoneAt: undefined, ...over }) as unknown as Update;

describe('最近更新', () => {
  it('每处从主题往大里数到主干；同名的分支不认错', () => {
    expect(chains(trunks, update({ did: [step('add', 'n1', '咖啡', '冲煮', '手冲'), step('add', 'n2', '种花', '冲煮')] }))).toEqual([
      ['n1', 'w1', 'b1', 't1'],
      ['n2', 'b2', 't2'],
    ]);
  });

  it('树上找不到的那几层略过', () => {
    expect(chains(trunks, update({ did: [step('add', 'n1', '没有', '这层')] }))).toEqual([['n1']]);
  });

  it('给同一个主题做的几件收到一起，先后不变（防：一条收藏补了四处，主题的名字列四遍）', () => {
    const did = [step('add', 'n1'), { ...step('add', 'n2'), text: '新建主题' }, { ...step('add', 'n1'), text: '补充「磨豆」' }];
    expect(byTopic(did).map((one) => [one.topic.id, one.lines])).toEqual([['n1', ['补充「水温」', '补充「磨豆」']], ['n2', ['新建主题']]]);
    expect(chains(trunks, update({ did }))).toEqual([['n1'], ['n2']]);
  });

  it('题目：条目、收藏、头一步，依次取', () => {
    expect(titleOf(update({ entry: { id: 'e', title: '条目题' } }))).toBe('条目题');
    expect(titleOf(update({ item: { title: '收藏题' } as unknown as Update['item'] }))).toBe('收藏题');
    expect(titleOf(update({ did: [step('edit', 'n1')] }))).toBe('补充「水温」');
  });

  it('一回改了好几处的题目带上几处；不是哪条收藏带来的写 AI 查证（防：重新核对标记那一回，看着像归进来一条没有名字的收藏）', () => {
    const checked = update({ by: 'ai', did: [step('correct', 'n1'), step('correct', 'n2'), step('correct', 'n2')] });
    expect(titleOf(checked)).toBe('补充「水温」 等 3 处');
    expect(broughtBy(checked, undefined)).toBe('AI 查证');
    expect(broughtBy({ ...checked, entry: { id: 'e', title: '条目题' } }, undefined)).toBe('AI 归入');
    expect(broughtBy({ ...checked, item: { author: '陈默' } as unknown as Update['item'] }, 'X')).toBe('陈默');
    expect(broughtBy({ ...checked, by: 'user' }, undefined)).toBe('我改的');
    // himind 自己读一份拖进来的文件写的：没有条目、没有作者，写是哪一栏的
    expect(broughtBy({ ...checked, item: { author: '' } as unknown as Update['item'] }, '文件')).toBe('文件');
  });

  it('只有新建出来的主题能挪，撤回过的不能', () => {
    const made = update({ did: [step('add', 'n1'), step('new_topic', 'n2')] });
    expect(movable(made)?.id).toBe('n2');
    expect(movable(update({ did: [step('add', 'n1')] }))).toBeUndefined();
    expect(movable({ ...made, undoneAt: '2026-01-02T00:00:00Z' })).toBeUndefined();
  });
});

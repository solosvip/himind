import { describe, expect, it } from 'vitest';
import type { Nearby } from '../../bridge';
import { branchNear, nearest, nearName } from './places';

const topic: Nearby = { id: 'n1', name: '手冲发酸怎么调', path: ['咖啡', '冲煮'], kind: 'topic' };
const branch: Nearby = { id: 'n2', name: '冲煮', path: ['咖啡'], kind: 'branch' };
const trunk: Nearby = { id: 'n3', name: '咖啡', path: [], kind: 'trunk' };

describe('待归类的一项像树上哪一处', () => {
  it('有像的主题就认主题，哪怕它排在后面（防：前面是一根主干，「归入相近主题」把它当主题归，后台不收）', () => {
    expect(nearest([trunk, topic])).toBe(topic);
  });
  it('只有主干、分支的认头一处；一处都没有是空的', () => {
    expect(nearest([branch, trunk])).toBe(branch);
    expect(nearest([])).toBeUndefined();
  });
  it('主题只写名字，主干、分支连上面几层一起写（防：只写「冲煮」，不知道在哪根主干下）', () => {
    expect([topic, branch, trunk].map(nearName)).toEqual(['手冲发酸怎么调', '咖啡 › 冲煮', '咖啡']);
  });
  it('新主题先放在哪：像主题的和它同一支，像分支的就是那一支（防：退到上一层，建到主干上去了）', () => {
    expect([topic, branch, trunk, undefined].map(branchNear)).toEqual([['咖啡', '冲煮'], ['咖啡', '冲煮'], ['咖啡'], []]);
  });
});

import { describe, expect, it } from 'vitest';
import type { TreeNode } from '../../bridge';
import { aboveOf } from './trunkPath';

const node = (id: string, children: TreeNode[] = []) => ({ id, children }) as unknown as TreeNode;
const trunks = [node('a', [node('a1', [node('a11')])]), node('b', [node('b1')])];

describe('走进一层时左栏要展开哪几层', () => {
  it('上面的每一层都在，自己不算（展不展开它由人）', () => {
    expect(aboveOf(trunks, 'a11')).toEqual(['a', 'a1']);
    expect(aboveOf(trunks, 'b1')).toEqual(['b']);
  });

  it('主干自己、找不到的：不用展开', () => {
    expect(aboveOf(trunks, 'b')).toEqual([]);
    expect(aboveOf(trunks, 'zz')).toEqual([]);
  });
});

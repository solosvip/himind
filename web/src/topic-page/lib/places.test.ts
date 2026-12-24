import { describe, expect, it, vi } from 'vitest';
import type { KnowledgeBranch, TreeNode } from '../../bridge';
import { nearbyTopics, placeEntries } from './places';

const node = (id: string, children: TreeNode[] = []) => ({ id, name: `层${id}`, children }) as unknown as TreeNode;

describe('移动到哪', () => {
  it('有下一层的点开先是「就放在这一层」，现在那一层打勾、点不动', () => {
    const pick = vi.fn();
    const [trunk, leaf] = placeEntries([node('a', [node('a1')]), node('b')], 'a1', pick);
    const sub = (trunk as unknown as { submenu: { label?: string; disabled?: boolean; onSelect?: () => void }[] }).submenu;
    expect(sub.map((one) => one.label)).toEqual(['层a', undefined, '层a1']);
    expect(sub[2]).toMatchObject({ disabled: true });
    (leaf as { onSelect(): void }).onSelect();
    expect(pick).toHaveBeenCalledWith(expect.objectContaining({ id: 'b' }));
  });
});

describe('合并到哪个主题', () => {
  it('同一层的在前、相关的在后，不含自己、不重复', () => {
    const page = { groups: [{ rows: [{ id: 't1', name: '一' }, { id: 'me', name: '自己' }] }] } as unknown as KnowledgeBranch;
    const related = [{ id: 't1', name: '一' }, { id: 't9', name: '九' }];
    expect(nearbyTopics(page, related, 'me')).toEqual([{ id: 't1', name: '一' }, { id: 't9', name: '九' }]);
    expect(nearbyTopics(null, related, 't9')).toEqual([{ id: 't1', name: '一' }]);
  });
});

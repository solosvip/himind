// 菜单里键盘怎么走：跳过分隔线、小标题、灰掉的；头尾接上；打字跳到这几个字开头的项
import { describe, expect, it } from 'vitest';
import { first, hasChecks, jump, last, step, stops, type MenuEntry } from './menuModel';

const entries: MenuEntry[] = [
  { kind: 'heading', label: '这一条' },
  { label: '标为已读' },
  { label: '标星', checked: true },
  { kind: 'separator' },
  { label: '放进分类', disabled: true },
  { label: '复制路径给 AI' },
  { kind: 'separator' },
  { label: '移到废纸篓', danger: true },
];

describe('菜单里的键盘', () => {
  it('能停的只有能点的项', () => {
    expect(stops(entries)).toEqual([1, 2, 5, 7]);
    expect(first(entries)).toBe(1);
    expect(last(entries)).toBe(7);
  });
  it('↓ 跳过分隔线和灰掉的，到底接回第一项', () => {
    expect(step(entries, 2, 1)).toBe(5);
    expect(step(entries, 7, 1)).toBe(1);
  });
  it('↑ 到头接回最后一项；还没高亮时 ↓ 到第一项、↑ 到最后一项', () => {
    expect(step(entries, 1, -1)).toBe(7);
    expect(step(entries, -1, 1)).toBe(1);
    expect(step(entries, -1, -1)).toBe(7);
  });
  it('直接挑的那种行也停得住、打字也跳得到', () => {
    const list: MenuEntry[] = [{ kind: 'choices', label: '播放速度', options: [] }, { kind: 'separator' }, { label: '下载视频', submenu: [] }];
    expect(stops(list)).toEqual([0, 2]);
    expect(jump(list, 2, '播')).toBe(0);
  });
  it('全灰掉的菜单：哪儿也不去', () => {
    expect(step([{ label: '甲', disabled: true }], -1, 1)).toBe(-1);
  });
  it('打一个字：从下一项找起这个字开头的', () => {
    expect(jump(entries, 1, '移')).toBe(7);
    expect(jump(entries, -1, '标')).toBe(1);
    expect(jump(entries, 1, '标')).toBe(2);
  });
  it('连着打几个字：从当前项找起，还对得上就不动', () => {
    expect(jump(entries, 2, '标星')).toBe(2);
    expect(jump(entries, 1, '复制')).toBe(5);
  });
  it('灰掉的项打字也跳不过去；找不到就不动', () => {
    expect(jump(entries, 1, '放')).toBe(1);
    expect(jump(entries, 1, '没有')).toBe(1);
  });
  it('一组里有打勾的项，这一组留出打勾那一列', () => {
    expect(hasChecks(entries)).toBe(true);
    expect(hasChecks([{ label: '甲' }])).toBe(false);
  });
});

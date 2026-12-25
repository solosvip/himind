import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseProjectTags, parseTagsChanged, PROJECT_TAGS_PATHS } from './projectTagsProtocol';
import { createShell } from './shell';

describe('GitHub 标签表和待确认的建议（GitHub这条线第 15 张）', () => {
  test('读得懂后台写的；没写说明的是 null；读不懂的那一个丢掉，缺一栏整份不认', () => {
    const tags = parseProjectTags(samples.projectTags)!;
    expect(tags.usage).toEqual([{ name: '智能家居', count: 2, note: '控制家里的灯和电器' }, { name: 'AI 助手', count: 0, note: null }]);
    expect(tags.tech).toEqual([{ name: 'Swift', count: 1, note: null }]);
    expect(tags.proposals).toEqual([
      { id: 3, kind: 'tag', name: '台灯', projects: [{ id: 7, name: 'tiny-lamp' }] },
      { id: 4, kind: 'category', name: '硬件', projects: [{ id: 7, name: 'tiny-lamp' }, { id: 8, name: 'desk-fan' }] },
    ]);
    const broken = [{ id: 1, kind: 'other', name: 'x', projects: [] }];
    expect(parseProjectTags({ usage: [{ name: 3, count: 1 }, { name: '台灯', count: 1 }], tech: [], proposals: broken }))
      .toEqual({ usage: [{ name: '台灯', count: 1, note: null }], tech: [], proposals: [] });
    for (const bad of [null, { usage: [] }, { usage: [], tech: [] }]) expect(parseProjectTags(bad)).toBeNull();
  });

  test('改完回的：几个项目跟着变了、几个满了没加上；没写满了的是 0', () => {
    expect(parseTagsChanged(samples.projectTagsChanged)).toEqual({
      tags: { usage: [{ name: '台灯', count: 1, note: null }], tech: [], proposals: [] }, projects: 1, full: 2,
    });
    expect(parseTagsChanged({ ...samples.projectTagsChanged, full: undefined })!.full).toBe(0);
    expect(parseTagsChanged({ projects: 1 })).toBeNull();
  });

  test('发给外框的几条和样例一样', () => {
    const sent: Record<string, unknown>[] = [];
    const shell = createShell({ post: (message) => void sent.push(message as unknown as Record<string, unknown>), listen: () => () => {} });
    void shell.projectTags.list();
    void shell.projectTags.change({ action: 'merge', names: ['台灯', '夜灯'], to: '灯具' });
    const mine = sent.filter((one) => PROJECT_TAGS_PATHS.includes(String(one.path)));
    (['requestProjectTags', 'changeProjectTags'] as const)
      .forEach((name, index) => expect({ ...mine[index], id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]));
  });
});

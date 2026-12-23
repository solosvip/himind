// 详情里只在备份里的那份（备份整理第 10 张）：照样例读得懂；旧后台不写、写错了都当没有，详情照旧画。
import { describe, expect, it } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDetailBackup } from './detailBackup';
import { parseDetail } from './detailProtocol';

const sample = samples.detail as unknown as Record<string, unknown>;

describe('详情里只在备份里的图片、视频', () => {
  it('照样例读：文件夹、两类、文件名、在哪个位置、定了恢复、没成的原因', () => {
    expect(parseDetail(sample)!.backup).toEqual({
      folder: '收藏/X/@amu_tools/2026-10-22 一个好用的小工具',
      kinds: ['only', 'broken'],
      images: ['3.webp'],
      videos: ['5.mp4'],
      places: ['t7'],
      restoring: true,
      problem: '备份中没有此文件',
    });
  });

  it('旧后台不写：没有；写错了也当没有，详情照旧读得出来', () => {
    const { backup, ...old } = sample;
    expect(backup).toBeDefined();
    expect(parseDetail(old)!.backup).toBeNull();
    expect(parseDetail({ ...sample, backup: { ...(backup as object), kinds: ['local'] } })!.backup).toBeNull();
    expect(parseDetail({ ...sample, backup: { ...(backup as object), images: [1] } })!.root.text).toBe('第一行\n第二行 https://example.com');
  });

  it('没成的原因不写是 null', () => {
    const { problem, ...rest } = (sample.backup as Record<string, unknown>);
    expect(problem).toBe('备份中没有此文件');
    expect(parseDetailBackup({ ...rest, restoring: false })).toMatchObject({ restoring: false, problem: null });
  });
});

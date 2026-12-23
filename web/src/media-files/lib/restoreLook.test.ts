// 详情里「从备份恢复」那一处写什么（备份整理第 10 张）：没定、点了、定了在等硬盘、没成；哪几个文件算只在备份里。
import { expect, test } from 'vitest';
import type { DetailBackup } from '../../bridge';
import { failedText, restorable, restoreLook, waitingText } from './restoreLook';

const backup = (more: Partial<DetailBackup> = {}): DetailBackup => ({
  folder: '收藏/X/@a/一条',
  kinds: ['only'],
  images: ['1.webp', '3.webp'],
  videos: ['5.mp4'],
  places: ['t7'],
  restoring: false,
  problem: null,
  ...more,
});
const t7 = (reachable: boolean) => ({ id: 't7', name: 'Samsung T7', reachable });
const nas = (reachable: boolean) => ({ id: 'nas', name: '家里的 NAS', reachable });

test('没定是一颗按钮；刚点了、后台还没回，先当在恢复', () => {
  expect(restoreLook(backup(), false, null)).toEqual({ phase: 'ready' });
  expect(restoreLook(backup(), true, null)).toEqual({ phase: 'busy' });
});

test('定了：它在的位置连着就是在恢复；都没连上写在等哪一个（别的位置连着不算）', () => {
  const restoring = backup({ restoring: true });
  expect(restoreLook(restoring, false, [t7(true), nas(false)])).toEqual({ phase: 'busy' });
  expect(restoreLook(restoring, false, [t7(false), nas(true)])).toEqual({ phase: 'waiting', places: ['Samsung T7'] });
});

test('删了还没备份过一回的没记在哪：哪个位置都可能有，一个连着就在恢复，都没连上一起写', () => {
  const anywhere = backup({ restoring: true, places: [] });
  expect(restoreLook(anywhere, false, [t7(false), nas(true)])).toEqual({ phase: 'busy' });
  expect(restoreLook(anywhere, false, [t7(false), nas(false)])).toEqual({ phase: 'waiting', places: ['Samsung T7', '家里的 NAS'] });
  expect(waitingText(['Samsung T7', '家里的 NAS'])).toBe('连接「Samsung T7」「家里的 NAS」后自动恢复');
});

test('位置被移除了、对不上：不写在等一个不存在的位置，当在恢复（后台会说没成）', () => {
  expect(restoreLook(backup({ restoring: true }), false, [nas(false)])).toEqual({ phase: 'busy' });
});

test('定了、没成：写原因、能重试；点了重试先当在恢复', () => {
  const failed = backup({ restoring: true, problem: '备份中没有此文件' });
  expect(restoreLook(failed, false, [t7(true)])).toEqual({ phase: 'failed', problem: '备份中没有此文件' });
  expect(restoreLook(failed, true, [t7(true)])).toEqual({ phase: 'busy' });
  expect(failedText('备份中没有此文件')).toBe('未能恢复：备份中没有此文件');
});

test('只在备份里：图片照 图片/ 里的名字，视频照封面或 视频/ 里的名字；没有那份就都不算', () => {
  expect(restorable(backup(), { image: '3.webp' })).toBe(true);
  expect(restorable(backup(), { image: '2.webp' })).toBe(false);
  expect(restorable(backup(), { image: '4.webp', video: '5.mp4' })).toBe(true);
  expect(restorable(backup(), { image: null, video: '6.mp4' })).toBe(false);
  expect(restorable(null, { image: '1.webp' })).toBe(false);
});

test('电脑上拖进来的原件只在备份里：整条就一份，不看名字（图片不给文件名、视频照原文件名、文件什么都不给，都算）', () => {
  const dragged = backup({ images: [], videos: [], original: true });
  expect(restorable(dragged, { image: null })).toBe(true);
  expect(restorable(dragged, { video: '老录像.avi' })).toBe(true);
  expect(restorable(dragged, {})).toBe(true);
});

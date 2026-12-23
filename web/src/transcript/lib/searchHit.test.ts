// 哪个视频的文字稿里有搜到的词（待定第 44 张第二块）：有的那张卡片打开详情时自己展开
import { expect, test } from 'vitest';
import type { Transcript } from '../../bridge';
import { transcriptHas } from './searchHit';

const done = (patch: Partial<Transcript>): Transcript => ({ state: 'done', progress: 100, error: null, segments: [], tidied: null, tidying: null, models: null, translation: null, ...patch });

test('时间线、整理稿、翻好的都算，英文不分大小写；没转好、没有词不算', () => {
  expect(transcriptHas(done({ segments: [{ start: 0, end: 3, text: 'we use Claude every day' }] }), ['claude'])).toBe(true);
  expect(transcriptHas(done({ tidied: '整理稿里写了提示词' }), ['提示词'])).toBe(true);
  expect(transcriptHas(done({ translation: { segments: ['我们每天都用它'], tidied: null } }), ['每天'])).toBe(true);
  expect(transcriptHas(done({ segments: [{ start: 0, end: 3, text: 'nothing here' }] }), ['claude'])).toBe(false);
  expect(transcriptHas({ ...done({ tidied: 'Claude' }), state: 'running' }, ['claude'])).toBe(false);
  expect(transcriptHas(null, ['claude'])).toBe(false);
  expect(transcriptHas(done({ tidied: 'Claude' }), [])).toBe(false);
});

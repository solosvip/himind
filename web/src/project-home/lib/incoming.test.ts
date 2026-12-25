import { expect, test } from 'vitest';
import type { WaitingLink } from '../../bridge';
import { incomingOf, justSaved } from './incoming';

const one = (name: string, state: 'queued' | 'running' | 'paused' | 'failed', from: WaitingLink['from'] = 'GitHub 首页'): WaitingLink => ({
  source: 'github', url: `https://github.com/made-up-author/${name}`, receivedAt: new Date('2026-11-10T01:00:00Z'), from, site: null,
  fetch: { state, why: null, until: null, canRetry: state === 'failed' },
});

test('窗口里贴的、手机发来的都在；跟着星标没收成的、别的来源的不在（防：早就删掉的一批项目一直占着首页）', () => {
  const others: WaitingLink[] = [one('old', 'failed', 'GitHub 星标'), { ...one('x', 'queued'), source: 'web', url: 'https://example.com/a/b', fetch: null }];
  expect(incomingOf([one('lamp', 'running'), one('desk', 'failed', 'iPhone'), ...others]).map((it) => it.link.name)).toEqual(['lamp', 'desk']);
});

test('名单里刚划掉的认得出：收好了的留一会儿等墙上出来，没收成的是用户移走的，不留', () => {
  const before = incomingOf([one('lamp', 'running'), one('desk', 'failed'), one('sofa', 'queued')]);
  expect(justSaved(before, incomingOf([one('Sofa', 'running')])).map((it) => it.link.name)).toEqual(['lamp']);
});

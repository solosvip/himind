import { expect, test } from 'vitest';
import { readYouTube, seekMessage } from './youtubeMessages';

test('中转页说的几种话都读得出：能放、放到第几秒、在不在放、不给放（带错号）、没联网', () => {
  expect(readYouTube({ himind: 'youtube', type: 'ready', duration: 754 })).toEqual({ type: 'ready', duration: 754 });
  expect(readYouTube({ himind: 'youtube', type: 'time', at: 12.5 })).toEqual({ type: 'time', at: 12.5 });
  expect(readYouTube({ himind: 'youtube', type: 'state', state: 1 })).toEqual({ type: 'state', playing: true });
  expect(readYouTube({ himind: 'youtube', type: 'state', state: 2 })).toEqual({ type: 'state', playing: false });
  expect(readYouTube({ himind: 'youtube', type: 'error', code: 150 })).toEqual({ type: 'error', code: 150 });
  expect(readYouTube({ himind: 'youtube', type: 'offline' })).toEqual({ type: 'offline' });
});

test('别人的消息、读不懂的不理（防：YouTube 播放器自己发的、别的框发的消息被当成能放、放不了）', () => {
  expect(readYouTube({ event: 'infoDelivery', info: { currentTime: 3 } })).toBeNull();
  expect(readYouTube('{"himind":"youtube","type":"ready"}')).toBeNull();
  expect(readYouTube({ himind: 'other', type: 'ready' })).toBeNull();
  expect(readYouTube({ himind: 'youtube', type: 'time', at: -1 })).toBeNull();
  expect(readYouTube({ himind: 'youtube', type: 'time', at: 'x' })).toBeNull();
  expect(readYouTube({ himind: 'youtube', type: 'jump' })).toBeNull();
  expect(readYouTube(null)).toBeNull();
});

test('能放了没说总长、不给放没带错号也照样算（防：YouTube 改了少给一样就卡在「等着」）', () => {
  expect(readYouTube({ himind: 'youtube', type: 'ready' })).toEqual({ type: 'ready', duration: null });
  expect(readYouTube({ himind: 'youtube', type: 'error' })).toEqual({ type: 'error', code: null });
});

test('叫中转页跳过去的话照它认的样子写', () => {
  expect(seekMessage(375)).toEqual({ himind: 'youtube', type: 'seek', at: 375 });
});

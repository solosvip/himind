import { expect, it } from 'vitest';
import { playerAt } from './useOnlinePlayer';

it('官方播放器从第几秒放写成 &t=，从头放不写（防：点了文字稿的一句还是从头放）', () => {
  const player = 'https://player.bilibili.com/player.html?bvid=BV1Fake00002&p=2&autoplay=1&danmaku=0';
  expect(playerAt(player, 72.6)).toBe(`${player}&t=72`);
  expect(playerAt(player, 0)).toBe(player);
});

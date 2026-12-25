// 哔哩哔哩的视频存的时候没带来字幕（哔哩哔哩这条线第 08 张）：在「转写」下面说为什么、怎么补上。真没有字幕的不说，和抖音一样只有「转写」。
import type { Uncaptioned } from '../../bridge';

const TEXT: Record<Uncaptioned, string> = {
  login: '保存时未登录哔哩哔哩，未获取到字幕。登录后重新抓取可补上字幕。',
  unread: '保存时未获取到字幕，重新抓取可补上字幕。',
  unopened: '保存时未打开视频页，未获取到字幕。打开视频重新抓取可补上字幕。',
};

/** 多集的只有存的时候在看的那一集带得来字幕 */
const EPISODE_UNOPENED = '保存时未打开这一集，未获取到字幕。打开这一集重新抓取可补上字幕。';

export const uncaptionedText = (why: Uncaptioned | null, episodes = false): string | null =>
  why ? (why === 'unopened' && episodes ? EPISODE_UNOPENED : TEXT[why]) : null;

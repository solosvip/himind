// 从按意思搜的结果点开一条（搜索第 07 张）：详情里命中的那张图、那个视频——那一格框起来（和列表里一样的 sh-hit），
// 第一次画出来时滚到它（只滚一回：收起又展开评论、换了一档视频不再滚），视频从命中的那一秒开始放。
// 详情（tweet-detail）给一个 MediaFocus，一叠图（MediaStack）、引用里的网格各自照文件名认是不是它（图片是 file，视频是 video.file）。
import { createContext, useContext } from 'react';
import type { DetailMedium } from '../../bridge';

export interface MediaFocus {
  /** 这条收藏里的文件名（2.webp、6.mp4） */
  name: string;
  /** 视频从第几秒放；图片是 null */
  second: number | null;
  /** 第一次画出它的那一格问一声：是 true 就滚过去（之后都是 false） */
  claim(): boolean;
}

export const MediaFocusContext = createContext<MediaFocus | null>(null);

export const useMediaFocus = () => useContext(MediaFocusContext);

export const isFocused = (focus: MediaFocus | null, one: { file?: DetailMedium['file']; video?: Pick<NonNullable<DetailMedium['video']>, 'file'> | null }) =>
  focus !== null && (one.file === focus.name || one.video?.file === focus.name);

/** 第一次画出命中的那一格：滚到它，放在看得见的正中 */
export function scrollToFocus(focus: MediaFocus | null, element: HTMLElement | null) {
  if (element && focus?.claim()) element.scrollIntoView({ block: 'center' });
}

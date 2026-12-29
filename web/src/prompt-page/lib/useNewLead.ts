// 展开着的这条换上了别的图、别的视频（提示词第 13 张）：说一声，好从新换上的那张看起。
import { useLayoutEffect, useRef } from 'react';
import type { Prompt } from '../../bridge';

/** 换上的总排在最前。地址一样、只是刚下载到电脑上的，还是原来那张 */
export function useNewLead({ media }: Pick<Prompt, 'media'>, then: () => void): void {
  const lead = media.find((one) => one.role !== 'reference'), was = useRef(lead);
  useLayoutEffect(() => {
    const before = was.current;
    was.current = lead;
    if (before?.url !== lead?.url || (before?.src && before.src !== lead?.src)) then();
  }, [lead]);
}

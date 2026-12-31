// 结果页工具栏上「搜什么」的菜单怎么写（搜索第 07 张，纯函数；按钮在 MeaningTool.tsx）：
// 「图片」「视频」后面写范围里有几条能搜，是 0 的灰着；还在数的也灰着、不写数；没数成的不灰着、不写数（不挡着搜，搜的时候后台自己说为什么）。
// 「文字」「全部」一直能选。灰着的下面说为什么，图片、视频各算各的：本机有下好的、还排着没算完的说「还在算」（去「本地处理」看），
// 没有才说「没下载」（去设置「资料库」开下载）；两种原因都有就两行。
import type { MediaCounts } from '../../bridge';
import { countText } from '../../shared';
import { WHATS, type WhatName } from './query';

/** 菜单要的数：还在数、没数成，或者数好了 */
export type Counted = MediaCounts | 'counting' | 'failed';

export interface WhatOption {
  value: WhatName;
  /** 能搜的几条；文字、全部不数，还在数、没数成也不写 */
  count?: string;
  disabled: boolean;
}

export interface MediaHint {
  text: string;
  /** 点了做什么 */
  action: string;
  /** 点了去设置的哪一页 */
  tab: 'AI 功能' | '收集';
}

/** 用着接口的向量模型：只搜得了字 */
export const WORDS_ONLY: MediaHint = { text: '使用本地模型时，可搜索图片和视频画面', action: '更换模型', tab: 'AI 功能' };

/** 要数的两种：后面数的是哪个、还排着的是哪个、没下载时搜不到的是什么 */
const KINDS = [
  { name: '图片', count: 'images', waiting: 'waitingImages', inside: '图片中的内容' },
  { name: '视频', count: 'videos', waiting: 'waitingVideos', inside: '视频画面' },
] as const satisfies readonly { name: WhatName; count: keyof MediaCounts; waiting: keyof MediaCounts; inside: string }[];
type Kind = (typeof KINDS)[number];
const kindOf = (what: WhatName): Kind | undefined => KINDS.find((one) => one.name === what);

export function whatOptions(counts: Counted): WhatOption[] {
  return WHATS.map((value) => {
    const kind = kindOf(value);
    if (!kind || counts === 'failed') return { value, disabled: false };
    if (counts === 'counting') return { value, disabled: true };
    return { value, count: countText(counts[kind.count]), disabled: counts[kind.count] === 0 };
  });
}

/** 挑着的这一种能不能搜：数出来是 0 的退回「文字」（换了范围以后它变成 0 了）；还在数、没数成先不动 */
export function usableWhat(what: WhatName, counts: Counted): WhatName {
  const kind = kindOf(what);
  return typeof counts === 'object' && kind && counts[kind.count] === 0 ? '文字' : what;
}

/** 菜单底下那几句话，和点了去哪；都能搜、还在数、没数成是空的 */
export function mediaHints(counts: Counted): MediaHint[] {
  if (typeof counts !== 'object') return [];
  const missing = KINDS.filter((kind) => counts[kind.count] === 0);
  const waiting = missing.filter((kind) => counts[kind.waiting] > 0);
  const idle = missing.filter((kind) => counts[kind.waiting] === 0);
  const names = (kinds: readonly Kind[]) => kinds.map((kind) => kind.name).join('、');
  const hints: MediaHint[] = [];
  if (waiting.length > 0) hints.push({ text: `${names(waiting)}正在建立索引，完成后即可搜索`, action: '查看', tab: 'AI 功能' });
  if (idle.length > 0) hints.push({ text: `未下载${names(idle)}，无法搜索${idle.length === 2 ? '其中的内容' : idle[0]!.inside}`, action: '打开设置', tab: '收集' });
  return hints;
}

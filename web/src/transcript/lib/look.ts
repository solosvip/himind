// 「视频文字」那一行每颗胶囊照什么画（视频转文字待定第 29 张），状态都写在胶囊里，说法照 DESIGN.md「十五、界面文字」：
// 还没转「转写」；排着灰点「正在排队」；在转呼吸的点「正在转写 34%」；在整理「正在校对」；转好了「文字稿」加向下的小箭头；没转成红点「转写失败 · 重试」。
// 接口断了、没连上原网站，放回去排着的（后台给排着的也写了 error，待定第 300 张）写「稍后自动转写 / 校对 / 翻译」。
// 为什么排着（等别的本地模型做完、在更新库、给搜索让路）、为什么没转成写在 why 里，鼠标停在胶囊上看。
// 一条里不止一个视频时前面写「视频 2 · 」（后台数的第几个，和 内容.md 一样）；转好的就写「视频 2」。
// 在转时转完了几段才写几成：一段还没转完（短视频只有一段）不写「0%」，免得看着像卡住了。
// 本机模型因为内存不够两个本地模型一起跑、排着的（后台写了 waitingFor，本地模型统一管理第 03 张），排着、在转都画成排着；
// 先照新的版本单补装库的（updating，第 02 张）也画成排着；给按意思搜让路的（在等「搜索」，第 04 张）写让搜索先用、搜完接着转。
// 声音要临时下、先下工具的（没有字幕的 YouTube 视频，YouTube这条线第 08 张；没下到本机的哔哩哔哩视频，哔哩哔哩这条线第 08 张；
// 在等「下载视频下载工具」）画成在做，写下到几成。
// 卡片里整理稿那一页的整理到哪了（第 05 张）在 tidyLook；卡片底下那行小字写谁转的、谁整理的在 modelsLine。
import { translatedPercent, waitsForTools, type Transcript, type TranscriptModels, type TranscriptTidying } from '../../bridge';
import type { DotState } from '../../parts';
import { memoryWaitText, SEARCH_WORK, UPDATE_ONCE } from '../../shared';

/** 胶囊点了做什么：叫后台转、重转、开收卡片；排着、在转的点了不算（null，再点会排两回） */
export type CapAct = 'start' | 'retry' | 'open' | null;

export interface CapLook {
  /** 胶囊里字前面的点；没有是 null */
  dot: DotState | null;
  label: string;
  /** 鼠标停上去看的：为什么排着、为什么没转成；没有是 null */
  why: string | null;
  act: CapAct;
  /** 给检查和样式认的：none、queued、running、failed、tidying、translating、done */
  phase: 'none' | Transcript['state'] | 'tidying' | 'translating';
}

/** 网站说没有声音的视频（Instagram这条线第 07 张）：转不出字，写这一句，不给「转写」；name 同下 */
export const silentText = (name: string | null): string => (name === null ? '视频中没有声音' : `${name} 没有声音`);

/** name 是「视频 2」，一条里只有一个视频时是 null */
export function capLook(transcript: Transcript | null, name: string | null): CapLook {
  const named = (state: string) => (name === null ? state : `${name} · ${state}`);
  if (!transcript) return { dot: null, label: named('转写'), why: null, act: 'start', phase: 'none' };
  const { state } = transcript;
  if (state === 'failed') return { dot: 'failed', label: named('转写失败 · 重试'), why: transcript.error, act: 'retry', phase: 'failed' };
  if (state === 'done') {
    const tidying = transcript.tidying;
    if (tidying && tidying.state !== 'failed') {
      const later = tidying.state === 'queued' && tidying.error;
      return { dot: TIDY[tidying.state].dot, label: named(later ? '稍后自动校对' : '正在校对'), why: later || null, act: 'open', phase: 'tidying' };
    }
    // 开着「外文的转完翻成中文」、排着翻、在翻（待定第 29 张）：和整理一样写在胶囊里，点开照样看原文
    const translating = transcript.translating;
    if (translating && translating.state !== 'failed') {
      const percent = translatedPercent(transcript.draftProgress);
      const later = translating.state === 'queued' && translating.error;
      const label = named(later ? '稍后自动翻译' : percent === null ? '正在翻译' : `正在翻译 ${percent}%`);
      return { dot: TIDY[translating.state].dot, label, why: later || null, act: 'open', phase: 'translating' };
    }
    return { dot: null, label: name ?? '文字稿', why: null, act: 'open', phase: 'done' };
  }
  const waiting = (why: string): CapLook => ({ dot: 'waiting', label: named('正在排队'), why, act: null, phase: state });
  if (transcript.updating) return waiting(`正在更新本地语音识别的组件（${UPDATE_ONCE}）`);
  const blocker = transcript.waitingFor;
  if (blocker && waitsForTools(blocker)) {
    const got = transcript.progress > 0 ? ` ${Math.round(transcript.progress * 100)}%` : '';
    return { dot: 'running', label: named(`正在${blocker}${got}`), why: '只需下载一次，下载完成后自动开始转写', act: null, phase: 'running' };
  }
  if (blocker) return waiting(blocker === SEARCH_WORK ? '已暂停，搜索完成后自动继续' : memoryWaitText(blocker));
  if (state === 'queued' && transcript.error) return { ...waiting(transcript.error), label: named('稍后自动转写') };
  if (state === 'queued') return waiting('正在等待其他视频完成');
  const done = transcript.progress > 0 ? ` ${Math.round(transcript.progress * 100)}%` : '';
  return { dot: 'running', label: named(`正在转写${done}`), why: null, act: null, phase: 'running' };
}

/** 整理稿那一页：排着整理、在整理、没整理成（原因鼠标停上去看，带「重试」） */
const TIDY: Record<TranscriptTidying['state'], { dot: DotState; label: string }> = {
  queued: { dot: 'waiting', label: '正在排队校对' },
  running: { dot: 'running', label: '正在校对' },
  failed: { dot: 'failed', label: '校对失败' },
};

export function tidyLook(tidying: TranscriptTidying): { dot: DotState; label: string; why: string | null } {
  const later = tidying.state === 'queued' && tidying.error;
  return { ...TIDY[tidying.state], ...(later ? { label: '稍后自动校对' } : {}), why: tidying.state === 'running' ? null : tidying.error };
}

/**
 * 卡片底下一行小字：「转写：whisper-1 · 校对：DeepSeek-V3 · 翻译：Gemini 轻量」（待定第 29 张）；以前转好的没记过，不写（null）。
 * 平台字幕当的文字稿（YouTube这条线第 05 张：后台记「YouTube 人工字幕（en）」「哔哩哔哩自动字幕」）不是转写出来的，照记的写，不加「转写：」
 */
export function modelsLine(models: TranscriptModels | null): string | null {
  const from = models?.transcribed;
  const parts = [
    from && (from.includes('字幕') ? from : `转写：${from}`),
    models?.tidied && `校对：${models.tidied}`,
    models?.translated && `翻译：${models.translated}`,
  ].filter(Boolean);
  return parts.length > 0 ? parts.join(' · ') : null;
}

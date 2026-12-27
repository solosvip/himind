// 翻到几成（后台的 ItemDetail.TranslationProgress）：详情的正文、视频的文字稿都用。正在翻的边翻边变；翻到一半停下的也带着，再翻只翻剩下的。
import { isFields, isInteger } from './protocol';

export interface TranslationProgress {
  /** 翻好了多少字、一共多少字（段有长有短，照段数算会忽快忽慢） */
  done: number;
  total: number;
  /** 一共分了几段 */
  pieces: number;
  /** 正在翻；false 是翻到一半停下了 */
  running: boolean;
}

/** 没有、读不懂都是 null（只少一条进度，不让整条详情读不出来） */
export function parseTranslationProgress(raw: unknown): TranslationProgress | null {
  if (!isFields(raw) || !isInteger(raw.done) || !isInteger(raw.total) || !isInteger(raw.pieces) || typeof raw.running !== 'boolean') return null;
  if (raw.total <= 0 || raw.done < 0 || raw.done > raw.total) return null;
  return { done: raw.done, total: raw.total, pieces: raw.pieces, running: raw.running };
}

/** 几段起才写百分比：一两段的一眨眼就好，写出来只会闪一下 */
const WORTH = 3;

/** 写成百分之几；不值得写的、没有的是 null。还没翻完不写 100 */
export const translatedPercent = (progress: TranslationProgress | null | undefined): number | null =>
  !progress || progress.pieces < WORTH ? null : Math.min(99, Math.floor((progress.done / progress.total) * 100));

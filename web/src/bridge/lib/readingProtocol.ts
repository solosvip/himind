// 设置「给其他 AI 用」里「收藏、知识库和提示词」那几条路和回话的格式（知识库第 07 张），照后台的 app/Sources/Shared/ReadingAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json 的 reading、readingTaken、readingGuide。接入说明里带着密钥：点「复制」时才要，网页不存。
import { isFields } from './protocol';

export const READING_PATH = '/v1/reading';
export const READING_CHANGE_PATH = '/v1/reading/change';
export const READING_GUIDE_PATH = '/v1/reading/guide';
/** 外框照它转给后台（WindowAPI.forwarded 里也是这几条） */
export const READING_PATHS: readonly string[] = [READING_PATH, READING_CHANGE_PATH, READING_GUIDE_PATH];

export interface Reading {
  /** 允许其他 AI 查阅 */
  on: boolean;
  /** 还允许往里存；on 关着时不管用 */
  saving: boolean;
  /** 那个服务没开起来（端口被别的程序占着）时说为什么；开着是 null */
  error: string | null;
}

/** 改一样：一回一个开关 */
export type ReadingChange = { on: boolean } | { saving: boolean };

export function parseReading(body: unknown): Reading | null {
  if (!isFields(body) || typeof body.on !== 'boolean' || typeof body.saving !== 'boolean') return null;
  if (body.error !== undefined && body.error !== null && typeof body.error !== 'string') return null;
  return { on: body.on, saving: body.saving, error: body.error ?? null };
}

/** 复制给 AI 的那段接入说明 */
export function parseReadingGuide(body: unknown): string | null {
  return isFields(body) && typeof body.text === 'string' && body.text ? body.text : null;
}

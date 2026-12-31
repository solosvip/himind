// 后台的一次回话读成 Result：没连上、没有了、没选模型、要先下小工具，各是一种原因（网页别处照 reason 决定说什么、给不给「去设置」的按钮），
// 别的没成照后台的原话。
import { ASSISTANT_PATHS } from './assistantProtocol';
import { COVERS_PATHS } from './coversProtocol';
import { DETAIL_PATH } from './detailProtocol';
import { INTROS_PATHS } from './introsProtocol';
import { PROMPTS_PATHS, TRANSLATE_PROMPT_PATH } from './promptsProtocol';
import { errorText, ITEMS_PATH } from './protocol';
import { CHECK_PATHS } from './checkProtocol';
import { EDIT_PATHS } from './editProtocol';
import { REPORT_PATHS } from './reportProtocol';
import { REWORK_PATHS } from './reworkProtocol';
import type { Result } from './shell';
import { transcribeRefused } from './transcribeApi';
import { AUTO_TRANSLATE_PATH, NO_MODEL_STATUS, TRANSCRIPT_TRANSLATE_PATH, TRANSLATE_PATH } from './translateProtocol';
import { UNDO_PATH } from './trashProtocol';

/** 后台说没选模型时，哪几条路各说哪一句（后台自己带了话的照它） */
const UNSET: readonly [paths: readonly string[], message: string][] = [
  [[TRANSLATE_PATH, TRANSCRIPT_TRANSLATE_PATH, TRANSLATE_PROMPT_PATH, AUTO_TRANSLATE_PATH], '未选择翻译模型'],
  [[...INTROS_PATHS, ...REWORK_PATHS], '未选择生成中文介绍的模型'],
  [COVERS_PATHS, '未选择图片生成模型'],
  [PROMPTS_PATHS, '未选择整理提示词的模型'],
  [ASSISTANT_PATHS, '未选择助手使用的模型'],
  [CHECK_PATHS, '未选择每日检查使用的模型'],
];
/** 404 是「这一样没有了」，不是出错 */
const GONE: readonly string[] = [ITEMS_PATH, DETAIL_PATH, ...PROMPTS_PATHS, ...REPORT_PATHS, ...EDIT_PATHS];

export function readReply<T>(path: string, reply: { status: number; body: unknown }, parse: (body: unknown) => T | null, what: string): Result<T> {
  const { status, body } = reply, said = errorText(body);
  if (status === 0) return { ok: false, reason: 'offline', message: said ?? '无法连接后台' };
  if (status === 404 && GONE.includes(path)) return { ok: false, reason: 'gone', message: said ?? '这条收藏已不存在' };
  const unset = status === NO_MODEL_STATUS && UNSET.find(([paths]) => paths.includes(path));
  if (unset) return { ok: false, reason: 'unset', message: said ?? unset[1] };
  // 转文字：点「转写」、几条一起转（第 04 张）没设好用什么转，点「校对」（第 05 张）没给「校对」分模型，都出「去设置」；没下视频下载工具的问一句
  const refused = transcribeRefused(path, status, said);
  if (refused) return refused;
  if (status === 410 && path === UNDO_PATH) return { ok: false, reason: 'gone', message: said ?? '这一步已撤销' };
  if (status !== 200) return { ok: false, reason: 'failed', message: said ?? `后台返回错误（${status}）` };
  const value = parse(body);
  return value === null ? { ok: false, reason: 'failed', message: `无法读取后台返回的${what}` } : { ok: true, value };
}

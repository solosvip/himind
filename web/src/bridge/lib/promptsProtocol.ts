// 提示词用的路和回话的格式（提示词第 01 张），照后台的 app/Sources/Shared/PromptAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 这里有：把一条收藏里的提示词整理出来、整理到哪了。
import type { ImportWire } from './importProtocol';
import { isCount, isFields } from './protocol';
import type { Result } from './shell';

export const GATHER_PATH = '/v1/prompts/gather';
export const GATHERING_PATH = '/v1/prompts/gathering';
export const PROMPTS_PATHS = [GATHER_PATH, GATHERING_PATH];

/** waiting 排着；downloading 在等图片下到电脑上；finding 模型在找；done 做完了；failed 没成，等用户再点 */
const PHASES = ['waiting', 'downloading', 'finding', 'done', 'failed'] as const;

/** 一条收藏的提示词整理到哪了 */
export interface Gathering {
  phase: (typeof PHASES)[number];
  /** 做完的：这一回整理出几条、另有几条没能对上原文（没存） */
  made: number;
  missed: number;
  /** 做完了、一条都没有：为什么 */
  none: string | null;
  /** 没成的、停在那儿等的：为什么。等的那种后面写明了还会自己再来 */
  problem: string | null;
}

export interface PromptsApi {
  /** 这一版的窗口里画不画提示词（九张工单全做完才放出来，规格「工单」）；没连上后台、说不准的是 null */
  shown(): Promise<boolean | null>;
  /** 把这条收藏里的提示词整理出来，整理过的重来一遍。没选模型 reason 是 unset，收藏没有了是 gone */
  gather(id: number): Promise<Result<Gathering>>;
  /** 整理到哪了；没整理过 reason 是 gone */
  gathering(id: number): Promise<Result<Gathering>>;
}

export function promptsApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): PromptsApi {
  return {
    async shown() {
      // 不写是哪一条：画的回「没写是哪一条」，不画的说没有这条路
      const reply = await get(GATHERING_PATH, [], parseGathering, '提示词');
      if (reply.ok || reply.reason === 'failed') return true;
      return reply.reason === 'gone' ? false : null;
    },
    gather: (id) => send('POST', GATHER_PATH, { id }, parseGathering, '提示词'),
    gathering: (id) => get(GATHERING_PATH, [`id=${id}`], parseGathering, '提示词'),
  };
}

const text = (value: unknown) => (typeof value === 'string' && value ? value : null);

export function parseGathering(body: unknown): Gathering | null {
  if (!isFields(body)) return null;
  const phase = PHASES.find((one) => one === body.phase);
  const { made = 0, missed = 0 } = body;
  if (!phase || !isCount(made) || !isCount(missed)) return null;
  return { phase, made, missed, none: text(body.none), problem: text(body.problem) };
}

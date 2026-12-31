// 每日检查（助手第 09 张）：每天一回，把新存的看一遍，像是不对的列成一张单子等用户点，不点不改。照后台的 app/Sources/Shared/CheckAPI.swift 写。
// 单子就是一批改动（editProtocol.ts，kind 是 check）：点「改」走再改一次，撤走撤销。开始看了、单子变了，外框推一声「assistant」。
import { parseDone, type EditDone } from './editProtocol';
import type { ImportWire } from './importProtocol';
import { isFields, isInteger, parseTime } from './protocol';
import type { Result } from './shell';

export const CHECK_PATH = '/v1/assistant/check';
export const CHECK_RUN_PATH = '/v1/assistant/check/run';
export const CHECK_DECLINE_PATH = '/v1/assistant/check/decline';
export const CHECK_PATHS = [CHECK_PATH, CHECK_RUN_PATH, CHECK_DECLINE_PATH];

export interface CheckSheet {
  /** 给它选了模型：没选就不看 */
  on: boolean;
  /** 正在看 */
  running: boolean;
  /** 单子是哪一批；一张都还没有的是 null */
  batch: number | null;
  /** 几处等用户点 */
  left: number;
  /** 上回看完是什么时候；那回没有新存的也算 */
  checkedAt: Date | null;
  /** 用户关掉了「每天自动检查」（待定第 302 张）：只等他点「立即检查」 */
  off: boolean;
}

export interface CheckApi {
  sheet(): Promise<Result<CheckSheet>>;
  /** 不等到时候，现在就看一遍；没给它选模型 reason 是 unset */
  run(): Promise<Result<CheckSheet>>;
  /** 这几处不改，以后也不再提；on 写 false 是又放回单子 */
  decline(batch: number, rows: readonly number[], on: boolean): Promise<Result<EditDone>>;
}

export const checkApi = ({ get, send }: Pick<ImportWire, 'get' | 'send'>): CheckApi => ({
  sheet: () => get(CHECK_PATH, [], parseSheet, '每日检查'),
  run: () => send('POST', CHECK_RUN_PATH, {}, parseSheet, '每日检查'),
  decline: (batch, rows, on) => send('POST', CHECK_DECLINE_PATH, { batch, rows, on }, parseDone, '每日检查'),
});

export function parseSheet(raw: unknown): CheckSheet | null {
  if (!isFields(raw) || typeof raw.on !== 'boolean' || typeof raw.running !== 'boolean' || !isInteger(raw.left)) return null;
  return {
    ...{ on: raw.on, running: raw.running, left: raw.left, batch: isInteger(raw.batch) ? raw.batch : null },
    checkedAt: raw.checked_at === undefined ? null : parseTime(raw.checked_at),
    off: raw.off === true,
  };
}

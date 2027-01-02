// himind 自己会做的几样，设置里各有一个开关（待定第 302 张）。照后台的 app/Sources/Shared/Automatic.swift 写，默认都开着；关了只等用户点。
import { isFields } from './protocol';

export const AUTOMATICS = ['filing', 'intros', 'prompts', 'check', 'drill', 'web', 'pictures'] as const;
/** 新收藏归类、GitHub 项目写介绍、新收藏里找提示词、每日检查、每月一回恢复演练、助手要用的时候上网查、新收藏的图片认字 */
export type Automatic = (typeof AUTOMATICS)[number];

/** 旧后台不写、少写的算开着；写的不是真假读不懂 */
export function parseAutomatic(raw: unknown): Record<Automatic, boolean> | null {
  if (raw !== undefined && !isFields(raw)) return null;
  const said = raw ?? {}, on = AUTOMATICS.map((one) => [one, said[one] ?? true] as const);
  return on.every(([, value]) => typeof value === 'boolean') ? (Object.fromEntries(on) as Record<Automatic, boolean>) : null;
}

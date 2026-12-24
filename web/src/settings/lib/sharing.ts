// 设置「模型」里「给本机其他程序用」那一组写什么（本地模型共享第 03 张，docs/adr/0018）：开关那一行下面那句、
// 每个程序用过没有、端口被占时说什么、复制接入信息时复制的几行字。照 DESIGN.md「十五、界面文字」：书面、简洁，数字单独写。
import type { Sharing, SharingProgram } from '../../bridge';
import { daysFrom, nextTimeText } from '../../shared';
import { versionText } from './scheduleText';

export const SHARING_TITLE = '给本机其他程序用';
export const SHARING_NOTE = '本机的其他程序可以像使用 OpenAI 接口一样，使用已开启的本地模型。仅限这台 Mac 访问。';

/** 开关那一行下面那句：关着说关了会怎样；开着写现在能用哪些模型，一个都没有时说先去开 */
export function switchDesc(sharing: Sharing): string {
  if (!sharing.on) return '关闭时，其他程序无法使用本地模型';
  if (sharing.error) return `端口 ${portOf(sharing.address)} 已被其他程序占用，暂时无法连接`;
  return sharing.models.length ? `可用模型：${sharing.models.map((one) => one.name).join('、')}` : NO_MODEL;
}

/** 添好程序后那一屏每个模型前面写它是干什么的，对方设置里哪一栏要什么就填哪个；不认识的一类只写「模型名」 */
export function modelLabel(kind: string): string {
  return MODEL_LABELS.get(kind) ?? '模型名';
}

const MODEL_LABELS = new Map([
  ['embedding', '向量模型'],
  ['transcription', '语音识别模型'],
]);

/** 一个下好、开着的本地模型都没有时 */
export const NO_MODEL = '暂无可用的模型，请先下载并开启上方的模型';

/** 「复制接入信息」「全部复制」复制的几行字：接口地址、密钥、每个能用的模型（前面写它是干什么的），贴给 AI 或别人一次就够；
 *  贴到别处没有「上方」，一个模型都没有时说去 himind 的哪里开 */
export function accessText(sharing: Pick<Sharing, 'address' | 'models'>, key: string): string {
  const models = sharing.models.length
    ? sharing.models.map((one) => `${modelLabel(one.kind)}：${one.name}`)
    : ['模型：暂无可用的模型，请先在 himind 设置的「模型」中下载并开启'];
  return ['himind 本地模型（用法与 OpenAI 接口相同）', `接口地址：${sharing.address}`, `密钥：${key}`, ...models].join('\n');
}

/** 地址里的端口（http://127.0.0.1:17862/v1 → 17862） */
export function portOf(address: string): string {
  return /:(\d+)(\/|$)/.exec(address.replace(/^\w+:\/\//, ''))?.[1] ?? '';
}

/** 一个程序那一行下面那句：今天用过的写几次、最近几点；以前用过的写哪天几点（和备份「历史版本」同一种写法）；没用过的写尚未使用 */
export function usedText(program: SharingProgram, now: Date): string {
  const last = parseMinute(program.lastUsed);
  if (!last) return '尚未使用';
  if (daysFrom(last, now) === 0 && program.today.requests) return `今天 ${program.today.requests.toLocaleString('en-US')} 次 · 最近 ${nextTimeText(last, now)}`;
  return `最近使用：${versionText(last, now)}`;
}

/** 后台写的「2026-12-04 21:05」（这台电脑的时区）；读不懂是 null */
function parseMinute(text: string | null): Date | null {
  const match = text && /^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/.exec(text);
  return match ? new Date(+match[1]!, +match[2]! - 1, +match[3]!, +match[4]!, +match[5]!) : null;
}

// 设置「功能分配」里「翻译」下面那几行写什么（待定第 274 张，AutoTranslateRows 用）：翻到哪了、为什么停着、几条没翻成、以前存的还有几条没翻。
// 只算字，不碰页面，好单独测。补翻以前的要花钱：先说有几条、多少个字母、大概多少钱，点了才翻。
import type { AutoTranslate, AutoTranslateAction } from '../../bridge';
import type { MarkState } from '../../parts';
import { countText } from '../../shared';
import { heldText, stoppedText } from './introsState';

export interface TranslateRow {
  key: 'now' | 'failed' | 'left';
  label: string;
  desc: string;
  tone?: 'error';
  mark: MarkState;
  action: Exclude<AutoTranslateAction, 'on' | 'off'> | null;
}

export const TRANSLATE_ACTIONS: Record<Exclude<AutoTranslateAction, 'on' | 'off'>, string> = { fill: '全部翻译', stop: '停止', retry: '重试' };

/** 一百万个字母大概多少钱（元）：最便宜的到最贵的，照 2026-12-30 各家的官方价和实际翻过的几条量的 */
const LOW = 6, HIGH = 100;

/** 翻这么多个字母大概花多少；subscribed：选的是本机 AI 工具、ChatGPT，用的是订阅里的额度 */
export function translateCost(letters: number, subscribed: boolean): string {
  const count = countText(letters, ' '), size = `共 ${count}${count.endsWith('万') ? '' : ' '}个字母`;
  if (subscribed) return `${size}，使用订阅中的额度，不另行收费`;
  const low = Math.round((letters * LOW) / 1e6), high = Math.round((letters * HIGH) / 1e6);
  const fee = high < 1 ? '不到 1 元' : low < 1 ? `不超过 ${high} 元` : `约 ${low}～${high} 元`;
  return `${size}，接口费用${fee}，视所选模型而定`;
}

/** 「57 条收藏、17 条提示词」：没有的那样不写 */
const kinds = ({ items, prompts }: AutoTranslate) =>
  [items && `${countText(items, ' ')} 条收藏`, prompts && `${countText(prompts, ' ')} 条提示词`].filter(Boolean).join('、');

export function translateRows(state: AutoTranslate, subscribed: boolean, now: Date): TranslateRow[] {
  const rows: TranslateRow[] = [];
  const rest = `还剩 ${countText(state.waiting, ' ')} 条`;
  if (state.waiting && state.stopped) {
    rows.push({ key: 'now', label: `自动翻译已停止，${rest}`, desc: stoppedText(state.stopped, state.until, now), tone: 'error', mark: 'failed', action: 'retry' });
  } else if (state.waiting) {
    const action = state.filling ? 'stop' : null;
    rows.push(state.held
      ? { key: 'now', label: `等待翻译，${rest}`, desc: heldText(state.held, state.until, now), mark: 'attention', action }
      : { key: 'now', label: `正在翻译，${rest}`, desc: '逐条翻译，期间可正常使用', mark: 'busy', action });
  }
  if (state.failed && !(state.waiting && state.stopped)) {
    rows.push({ key: 'failed', label: `${countText(state.failed, ' ')} 条内容未能翻译`, desc: '打开收藏可查看原因', mark: 'attention', action: 'retry' });
  }
  if (state.items || state.prompts) {
    rows.push({ key: 'left', label: `${kinds(state)}尚未翻译`, desc: translateCost(state.letters, subscribed), mark: 'idle', action: 'fill' });
  }
  return rows;
}

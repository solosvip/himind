// 设置「知识库」里「自动读取」那一组写什么（知识库第 39 张，StudyGroup 用）：一次存入太多等着确认的、读到哪了、为什么停着、花了多少、没读成的、以前收的还有多少。
// 只算字，不碰页面，好单独测。读要花钱：确认一批、补读以前的，都先说有几条、大约多少，点了才读。大约多少照最近读过的算，没读过的写不出来就不写。
import type { StudyMoney, StudyState } from '../../bridge';
import type { MarkState } from '../../parts';
import { countText } from '../../shared';
import { heldText, stoppedText } from './introsState';

/** 一颗按钮点了做什么；older 是打开挑来源、分类的窗口 */
export type StudyButton = 'start' | 'skip' | 'stop' | 'retry' | 'older';

export interface StudyRow {
  key: 'held' | 'now' | 'used' | 'failed' | 'older';
  label: string;
  desc: string;
  tone?: 'error';
  mark: MarkState;
  buttons: readonly StudyButton[];
}

export const STUDY_BUTTONS: Record<StudyButton, string> = { start: '开始读取', skip: '不读取', stop: '停止', retry: '重试', older: '选择' };

/** 「4.56 美元」：越大写得越粗 */
export function dollars(amount: number): string {
  if (amount < 0.01) return '不到 0.01 美元';
  return `${amount < 10 ? amount.toFixed(2) : amount < 100 ? amount.toFixed(1).replace(/\.0$/, '') : countText(Math.round(amount), ' ')} 美元`;
}

/** 花了多少：接口真要付的，和用订阅里的额度、照接口价折合的，分开说。没有数的是空的 */
export function moneyText(money: StudyMoney | null): string {
  return [money?.paid != null && `接口费用约 ${dollars(money.paid)}`, money?.worth != null && `订阅额度约合 ${dollars(money.worth)}`].filter(Boolean).join('，');
}

/** 读这么多条大约多少；没读过的写不出来，是空的 */
export function expected({ each }: Pick<StudyState, 'each'>, count: number): string {
  if (!count || !each) return '';
  const { paid, worth } = each;
  const costs = [paid !== null && `产生接口费用约 ${dollars(paid * count)}`, worth !== null && `消耗约合 ${dollars(worth * count)}的订阅额度`].filter(Boolean);
  return costs.length ? `预计${costs.join('，')}` : '';
}

const many = (count: number) => countText(count, ' ');

export function studyRows(state: StudyState, now: Date): StudyRow[] {
  if (!state.on) return [];
  const rows: StudyRow[] = [];
  const add = (row: StudyRow) => rows.push(row);
  const rest = `还剩 ${many(state.waiting)} 条`, until = state.until ? new Date(state.until) : null;
  if (state.held) {
    const cost = expected(state, state.held);
    add({ key: 'held', label: `新存入 ${many(state.held)} 条，等待确认`, desc: cost ? `一次存入较多，${cost}` : '一次存入较多，确认后开始读取', mark: 'attention',
          buttons: ['skip', 'start'] });
  }
  if (state.waiting && state.stopped) {
    add({ key: 'now', label: `自动读取已停止，${rest}`, desc: stoppedText(state.stopped, until, now), tone: 'error', mark: 'failed', buttons: ['retry'] });
  } else if (state.waiting) {
    const buttons: StudyButton[] = state.filling ? ['stop'] : [];
    add(state.paused
      ? { key: 'now', label: `等待读取，${rest}`, desc: heldText(state.paused, until, now), mark: 'attention', buttons }
      : { key: 'now', label: `正在读取，${rest}`, desc: '逐条读取，期间可正常使用', mark: 'busy', buttons });
  }
  if (state.failed && !(state.waiting && state.stopped)) {
    add({ key: 'failed', label: `${many(state.failed)} 条收藏未能读取`, desc: '多次尝试仍未成功', mark: 'attention', buttons: ['retry'] });
  }
  if (state.month.items) {
    const week = state.week && `本周额度已用 ${Math.round(state.week.used * 100)}%`;
    add({ key: 'used', label: `今天已读取 ${many(state.today)} 条`, mark: 'done', buttons: [],
          desc: [`本月共 ${many(state.month.items)} 条`, moneyText(state.month.money), week].filter(Boolean).join('，') });
  }
  if (state.older) {
    add({ key: 'older', label: `${many(state.older)} 条以前的收藏尚未读取`, mark: 'idle', buttons: ['older'],
          desc: expected(state, state.older).replace(/^预计/, '全部读取预计') || '可以按来源和分类选择要读取的内容' });
  }
  return rows;
}

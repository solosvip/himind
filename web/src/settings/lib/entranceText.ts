// 「收集」页「从哪里存进来」三行各写什么、左边亮哪种标记（界面整理第 07 张）：话照各自那一页的（pluginState、phoneState、telegramState），
// 这里只归成三种——on 正在收、attention 出了问题要你去改、off 还没设置或关着。
import type { PhoneInbox, PluginStatus, TelegramBot } from '../../bridge';
import { inboxLine } from './phoneState';
import { pluginState } from './pluginState';
import { botLine } from './telegramState';

export interface EntranceLine {
  text: string;
  state: 'on' | 'attention' | 'off';
}

const READING: EntranceLine = { text: '正在读取', state: 'off' };

export function pluginEntrance(status: PluginStatus | undefined, now: Date): EntranceLine {
  if (!status) return READING;
  const state = pluginState(status, now);
  if (state.kind === 'never') return { text: '未安装', state: 'off' };
  return { text: state.note, state: state.kind === 'connected' ? 'on' : 'attention' };
}

export function phoneEntrance(inbox: PhoneInbox | undefined, now: Date): EntranceLine {
  if (!inbox) return READING;
  const line = inboxLine(inbox, now);
  return { text: line.text, state: line.tone === 'error' ? 'attention' : inbox.state === 'watching' ? 'on' : 'off' };
}

export function botEntrance(bot: TelegramBot | undefined, now: Date): EntranceLine {
  if (!bot) return READING;
  // 还没贴口令时那一页说的是「按下方三个步骤」，这一行下面没有步骤
  if (bot.state === 'off') return { text: '未设置', state: 'off' };
  const line = botLine(bot, now);
  return { text: line.text, state: line.tone === 'error' ? 'attention' : bot.state === 'bound' ? 'on' : 'off' };
}

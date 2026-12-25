// 「收集」页「从哪里存进来」每行各写什么、左边亮哪种标记（界面整理第 07 张）：话照各自那一页的（pluginState、phoneState、telegramState、projects 的 stars），
// 这里只归成三种——on 正在收、attention 出了问题要你去改、off 还没设置或关着。
import type { GitHubStars, PhoneInbox, PluginStatus, TelegramBot } from '../../bridge';
import { needsYou, starsLine } from '../../projects';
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

export function starsEntrance(stars: GitHubStars | undefined, now: Date): EntranceLine {
  if (!stars) return READING;
  if (stars.stage === 'off') return { text: '未设置', state: 'off' };
  const { text } = starsLine(stars, now);
  if (!stars.on) return { text, state: 'off' };
  // 出了问题的先说问题；数完了等你选，那一页底下有按钮，这一行没有，多说一句
  if (stars.stage === 'choosing' && !stars.trouble) return { text: `${text}，请选择是否保存其余的`, state: 'attention' };
  return { text, state: needsYou(stars) ? 'attention' : 'on' };
}

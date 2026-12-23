// 设置「收集」里 Telegram 机器人那一行写什么、三步做到哪一步了（第 1 段第 26 张工单）：照后台说的机器人现在怎样。
// 出了问题的一句写清楚是哪种、去哪里改（连不上多半是国内没开代理）。
import type { TelegramBot } from '../../bridge';
import { agoText } from '../../shared';

export interface BotLine {
  text: string;
  tone?: 'error';
}

/** 三步各是什么样子：done 做完了（打勾）、now 该做这一步（亮着）、later 还没到 */
export type StepState = 'done' | 'now' | 'later';

export function botLine(bot: TelegramBot, now: Date): BotLine {
  switch (bot.state) {
    case 'off':
      return { text: '按下方三个步骤设置一次即可' };
    case 'waiting':
      return { text: `已连接，等待你给 @${bot.bot ?? '机器人'} 发送第一条消息` };
    case 'bound':
      return { text: bot.collectedAt ? `正在接收 · ${agoText(bot.collectedAt, now)}收到一条` : '正在接收。在 X 中点分享，选择 Telegram 发送给它' };
    case 'unreachable':
      return { text: '无法连接 Telegram。在中国大陆需开启代理，开启后约半分钟内自动连接', tone: 'error' };
    case 'bad_token':
      return { text: '口令无效：可能已在 BotFather 中更换口令或删除了机器人。请将新口令粘贴到下方', tone: 'error' };
    case 'failed':
      return { text: `Telegram 返回错误：${bot.message ?? '原因未知'}，稍后将自动重试`, tone: 'error' };
  }
}

/** 三步做到哪了；认下账号以后不出三步（null） */
export function botSteps(bot: TelegramBot): [StepState, StepState, StepState] | null {
  switch (bot.state) {
    case 'off':
      return ['now', 'now', 'later'];
    case 'bad_token':
      return ['done', 'now', 'later'];
    case 'waiting':
      return ['done', 'done', 'now'];
    default:
      // 收着；连不上、出错时：认下过账号的不出三步，还没认的停在第三步
      return bot.user ? null : ['done', 'done', 'now'];
  }
}

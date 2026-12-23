// 设置「收集」里「从 iPhone 收」那一行写什么（第 1 段第 25 张工单）：照后台说的现在收不收得到，加上上次收下是什么时候。
// 出了问题的一句写清楚是哪种、去哪里改；拒绝过读提醒事项的另带一个「打开系统设置」。
import type { PhoneInbox } from '../../bridge';
import { agoText } from '../../shared';

export interface InboxLine {
  text: string;
  /** error：红字（要用户去改什么） */
  tone?: 'error';
  /** 带一个「打开系统设置」 */
  privacy?: true;
}

/** 还不给二维码时那一行写什么：「himind」列表要先建好（开着就会建），不然快捷指令记不进去 */
export const codeHint = (inbox: PhoneInbox) => (inbox.qr ? '开启「从 iPhone 接收」后显示二维码' : '快捷指令正在准备，暂时无法扫码');

export function inboxLine(inbox: PhoneInbox, now: Date): InboxLine {
  switch (inbox.state) {
    case 'off':
      return { text: '已关闭，期间存入的内容会在开启后一并接收' };
    case 'checking':
      return { text: '正在连接提醒事项，首次开启时请在弹窗中选择「允许」' };
    case 'watching':
      return { text: inbox.collectedAt ? `已开启 · ${agoText(inbox.collectedAt, now)}收到一条` : '已开启，在 iPhone 上保存的内容会在几秒内出现' };
    case 'no_icloud':
      return { text: '本机的 iCloud 未开启提醒事项。请在「系统设置 › Apple 账户 › iCloud」中打开「提醒事项」', tone: 'error' };
    case 'denied':
      return { text: 'himind 尚无权读取提醒事项。请在系统设置的「提醒事项」中打开 himind', tone: 'error', privacy: true };
    case 'failed':
      return { text: inbox.message ?? '读取提醒事项时出错，请稍后再试', tone: 'error' };
  }
}

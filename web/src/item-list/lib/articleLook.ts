// 公众号列表怎么排（2026-12-05 用户拿微信「订阅号消息」的截图要的，看过小样定了只在设置「外观」里选）：
// 都是文章那一行（ArticleRow，界面整理第 05 张）：rows 只有标题和摘要、不放封面，cards 封面占满一栏放在下面；有人喜欢紧凑的，有人喜欢大图。
// 记在后台的设置里（wechat_look，和纸一样关掉再开还在、跟着资料库备份走），本机网页里留一份：刚打开、后台还没回话时先照它画，不闪一下。
// 改了马上照新的画，再存进后台；没存上退回原来的样子，说为什么。
import { useSyncExternalStore } from 'react';
import type { WechatLook, WindowShell } from '../../bridge';
import { showToast } from '../../parts';

export type ArticleLook = WechatLook;

const KEY = 'himind.wechatLook';
const listeners = new Set<() => void>();
let look: ArticleLook = readCache();
let shell: WindowShell | null = null;
/** 改了还没存进后台的回数：这时后台回的旧设置不拿来盖 */
let saving = 0;

function readCache(): ArticleLook {
  try {
    return localStorage.getItem(KEY) === 'cards' ? 'cards' : 'rows';
  } catch {
    return 'rows';
  }
}

function set(next: ArticleLook) {
  if (next === look) return;
  look = next;
  try {
    localStorage.setItem(KEY, next);
  } catch {
    // 存不下（存储被关）：下回打开先照不放封面画，后台回话了再改
  }
  for (const listener of listeners) listener();
}

/** 接上外框：问后台要记着的；后台这会儿没开，等它开了再要 */
export function startWechatLook(windowShell: WindowShell): () => void {
  shell = windowShell;
  const load = async () => {
    const result = await windowShell.settings.read();
    if (result.ok && !saving) set(result.value.wechatLook);
  };
  void load();
  return windowShell.subscribe((event) => {
    if (event.type === 'agent' && event.online) void load();
  });
}

/** 换一种排法（设置「外观」里点）：先照新的画，存不进后台说一声、退回去 */
export async function setWechatLook(next: ArticleLook): Promise<void> {
  const before = look;
  if (next === before) return;
  set(next);
  if (!shell) return;
  saving += 1;
  const result = await shell.settings.change({ wechatLook: next });
  saving -= 1;
  if (result.ok) return;
  if (look === next) set(before);
  showToast(result.reason === 'offline' ? '无法连接后台，公众号列表的排法未能保存' : `公众号列表的排法未能保存：${result.message}`, { icon: 'alert' });
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export const useWechatLook = (): ArticleLook => useSyncExternalStore(subscribe, () => look);

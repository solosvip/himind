// 提示条（DESIGN.md「零件」「反馈三档」）：结果不在眼前的事（进废纸篓、放进分类、入库、复制路径）右下角出一条，
// 能撤销的带「撤销」，能去看的带「查看」。4 秒左右自己走，鼠标停在上面时不走；多条往上叠、新的在最下面，最多留三条。
// 这里只管有哪几条、什么时候走（不碰页面，好单独测）；ToastLayer 照它画，走的那条淡出画完再叫 goneToast 拿掉。
import type { IconName } from '../../../icons';
import { createStore } from '../store';

export type ToastAction = { label: string; onClick: () => void };
export type ToastOptions = {
  /** 左边的图标（是勾时用表示完成的绿色）；null 是不要图标 */
  icon?: IconName | null;
  /** 「撤销」「查看」，最多两个；点了这一条就走 */
  actions?: readonly ToastAction[];
};
export type Toast = { id: number; message: string; icon: IconName | null; actions: readonly ToastAction[]; leaving: boolean };

const STAY_MS = 4000;
const MIN_LEFT_MS = 1500; // 鼠标停过再离开，至少再留这么久，来得及看完
const MAX = 3;

/** 每条还剩多久：left 是从 from 那一刻起还剩的；鼠标停着时 timer 是空的 */
type Clock = { left: number; from: number; timer?: ReturnType<typeof setTimeout> };

const store = createStore<readonly Toast[]>([]);
let nextId = 1;
const clocks = new Map<number, Clock>();

export const toastStore = { subscribe: store.subscribe, snapshot: store.get };

/** 右下角站着别的东西时，提示条离窗口底至少抬多高 */
export const toastLift = createStore(0);
/** 写在提示条自己那一层上：写在整页的根上，全页的样式都要重算一遍 */
export const liftToasts = (px: number) => px !== toastLift.get() && toastLift.set(px);

/** 出一条提示条；返回 close（提前让它走） */
export function showToast(message: string, { icon = 'check', actions = [] }: ToastOptions = {}) {
  const id = nextId++;
  const live = store.get().filter((t) => !t.leaving);
  store.set([...store.get(), { id, message, icon, actions, leaving: false }]);
  for (const old of live.slice(0, Math.max(0, live.length + 1 - MAX))) leaveToast(old.id);
  clocks.set(id, { left: STAY_MS, from: 0 });
  run(id);
  return { id, close: () => leaveToast(id) };
}

function run(id: number) {
  const clock = clocks.get(id);
  if (!clock) return;
  clock.from = Date.now();
  clock.timer = setTimeout(() => leaveToast(id), clock.left);
}

/** 鼠标停上来、键盘挪到它的按钮上：先不走 */
export function pauseToast(id: number) {
  const clock = clocks.get(id);
  if (!clock?.timer) return;
  clearTimeout(clock.timer);
  clock.timer = undefined;
  clock.left = Math.max(MIN_LEFT_MS, clock.left - (Date.now() - clock.from));
}

/** 鼠标离开、焦点挪走：接着数 */
export function resumeToast(id: number) {
  const clock = clocks.get(id);
  if (clock && !clock.timer) run(id);
}

/** 让它走（淡出）；已经在走的不管 */
export function leaveToast(id: number) {
  const toast = store.get().find((t) => t.id === id);
  if (!toast || toast.leaving) return;
  clearTimeout(clocks.get(id)?.timer);
  clocks.delete(id);
  store.set(store.get().map((t) => (t.id === id ? { ...t, leaving: true } : t)));
}

/** 淡出画完了，拿掉 */
export function goneToast(id: number) {
  clearTimeout(clocks.get(id)?.timer);
  clocks.delete(id);
  if (store.get().some((t) => t.id === id)) store.set(store.get().filter((t) => t.id !== id));
}

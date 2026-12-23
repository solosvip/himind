// 确认框（DESIGN.md「零件」「反馈三档」）：只给「彻底删除」这种做了就回不去的事用（从废纸篓永久删掉、清空废纸篓、删掉已经下好的媒体）；
// 别的删除都立即生效、能撤销，不弹它。另一种是选择框（tone: 'choice'）：改了设置要花时间、空间，两样都行、得选一个（打开下载时以前没下的补不补）。
// 样子是「靠左的宽框」（待定第 35 张）：标题、要点块（facts）、补充一句（detail）、靠右的两个按钮，不放图标。
// 按钮上面可以有一个勾（check）：确认时顺带做的一件事，默认不勾（关掉下载时「同时删除单独下载的 N 个」，下载与导出第 05 张）。
// askConfirm 返回 Promise<是否确认>；带勾的用 askConfirmChecked，连勾没勾一起回。
// 这里只管开着哪一个；ConfirmLayer 照它画，关掉的那个淡出画完再拿掉。
import type { Fact } from '../Facts';
import { closeFloat } from '../float/floatStore';
import { createStore } from '../store';

export type ConfirmOptions = {
  /** 一句话说要你决定什么：「彻底删除这条内容？」 */
  title: string;
  /** 数字和要点，排成灰底的几行（[是什么, 多少]）：图片 50 张 / 大小 约 285 MB */
  facts?: readonly Fact[];
  /** 要点下面接的几条（[是哪一条, 是什么]，一条一行、太长的截掉）和最后一行灰字（还有几条）：并入旧 Mac 多存的收藏时列前几条 */
  list?: readonly Fact[];
  more?: string;
  /** 要点下面的灰字：补充一句后果（「十五、界面文字」：最多一两句，内部机制不写） */
  detail?: string | readonly string[];
  /** 确认那个按钮上的字，写动作，默认「彻底删除」（「清空废纸篓」「开始下载」） */
  confirmLabel?: string;
  /** 另一个按钮上的字，默认「取消」（「保留」「以后再说」） */
  cancelLabel?: string;
  /** danger：确认的按钮是红的（做了回不去的，默认）；choice：强调色（两样都行、选一个） */
  tone?: 'danger' | 'choice';
  /** 一打开焦点在哪个上（↩ 按的就是它）：默认确认那个；默认答案是「不」的（删不删，默认留着）写 'no' */
  initial?: 'yes' | 'no';
  /** 按钮上面一个勾：确认时顺带做的一件事（默认不勾）；勾上以后确认那个按钮上的字换成 confirmLabel（比如连它算上能腾出多少） */
  check?: { label: string; confirmLabel?: string };
};

export type OpenConfirm = Required<Omit<ConfirmOptions, 'detail' | 'check'>> & {
  id: number;
  detail: readonly string[];
  check: ConfirmOptions['check'] | null;
  /** 关掉以后焦点还给谁：打开前有焦点的那个 */
  returnFocus: HTMLElement | null;
  resolve: (yes: boolean, checked: boolean) => void;
};

type State = { open: OpenConfirm | null; leaving: readonly OpenConfirm[] };

const store = createStore<State>({ open: null, leaving: [] });
let nextId = 1;

export const confirmStore = { subscribe: store.subscribe, snapshot: store.get };

/** 弹确认框；开着的菜单先关掉。已经开着一个时，那个算取消 */
export const askConfirm = (options: ConfirmOptions): Promise<boolean> => askConfirmChecked(options).then(({ yes }) => yes);

/** 带一个勾的确认框（options.check）：连勾没勾一起回；取消了 checked 总是 false */
export function askConfirmChecked({
  title, facts = [], list = [], more = '', detail, confirmLabel = '彻底删除', cancelLabel = '取消', tone = 'danger', initial = 'yes', check,
}: ConfirmOptions): Promise<{ yes: boolean; checked: boolean }> {
  closeFloat({ instant: true });
  answerConfirm(false);
  const active = document.activeElement;
  const returnFocus = active instanceof HTMLElement && active !== document.body ? active : null;
  const lines = detail === undefined ? [] : typeof detail === 'string' ? [detail] : detail;
  return new Promise((resolve) => {
    const answered = (yes: boolean, checked: boolean) => resolve({ yes, checked: yes && checked });
    const open = {
      id: nextId++, title, facts, list, more, detail: lines, confirmLabel, cancelLabel, tone, initial, check: check ?? null, returnFocus, resolve: answered,
    };
    store.set({ ...store.get(), open });
  });
}

/** 选了：true 是确认，false 是取消；checked 是按钮上面那个勾勾没勾 */
export function answerConfirm(yes: boolean, checked = false) {
  const { open, leaving } = store.get();
  if (!open) return;
  store.set({ open: null, leaving: [...leaving, open] });
  open.resolve(yes, checked);
}

/** 淡出画完了，拿掉 */
export function goneConfirm(id: number) {
  const { open, leaving } = store.get();
  if (leaving.some((c) => c.id === id)) store.set({ open, leaving: leaving.filter((c) => c.id !== id) });
}

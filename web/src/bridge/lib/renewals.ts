// 助手替用户改了设置、模型、开关这些（助手第 13 张）：改的不是这扇窗口，窗口里记着的都要再要一遍。
// 外框再说一回「后台在」（shell.renew），听着的各自再要；设置页那几份不听外框，照这里的回数再要。
let turns = 0;
const listeners = new Set<() => void>();

export const renewals = {
  get: () => turns,
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => void listeners.delete(listener);
  },
  next() {
    turns += 1;
    for (const listener of listeners) listener();
  },
};

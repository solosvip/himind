// 内存统筹（本地模型统一管理第 03 张，docs/adr/0012）：内存不够两个本地模型一起跑、排着时网页上说的话。
// blocker 是后台说的在等谁做完（那个本地模型干活时叫什么：「建索引」「转写」），mine 是排着的这件（「转写」「建索引」）。

/** 用户点了以后右下角的提示条 */
export function memoryQueuedText(blocker: string, mine: string): string {
  return `可用内存不足，${blocker}正在进行，${mine}已加入队列，稍后自动开始`;
}

/** 状态里写的那一句（详情里视频文字、设置「本地处理」），单独成句 */
export function memoryWaitText(blocker: string): string {
  return `正在等待${blocker}完成（可用内存不足，无法同时运行）`;
}

/** 后台说在等它的：按意思搜（本地模型统一管理第 04 张，内存不够时后台的转文字给它让路） */
export const SEARCH_WORK = '搜索';

/** 按意思搜时后台在做的（paused：「转写」）停下让路，右下角的提示条 */
export function memoryYieldText(paused: string): string {
  return `可用内存不足，${paused}已暂停，搜索完成后自动继续`;
}

/** 本地模型照新的版本单补装库时（本地模型统一管理第 02 张）跟在后面的那句，括号由用的地方加 */
export const UPDATE_ONCE = 'himind 更新后首次使用时进行，仅需一次';

/** 一个本地模型干活时约占多少内存：「6 GB」「4.5 GB」（字节按 1000 进位，和硬盘大小一样） */
export function memorySize(bytes: number): string {
  return `${Math.round(bytes / 1e8) / 10} GB`;
}

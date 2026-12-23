// 网页和外框之间的一条通道（从 shell.ts 拆出来）：把消息交给外框，外框发来的交给 receive；检查里的假外框（fake/fakeShell.ts）也照它给一条。
import type { Outgoing } from './protocol';

/** 拖进窗口的一个文件（第 33 张工单）：只交给假外框；MD 的一句话摘要网页按 Obsidian 的写法取好 */
export interface TakeFile {
  file: File;
  summary?: string;
}

/** 一条通道：把消息交给外框，外框发来的交给 receive */
export interface Transport {
  /** 能看还没接数据的来源（只有检查里的假外框是 true，第 31 张工单） */
  preview?: boolean;
  /** 后几段才接的也露出来：知识库、侧栏底部的任务、本地处理（第 34 张工单；只有检查里的假外框在 ?sources=all 时是 true；本地模型从搜索第 04 张起一直露） */
  later?: boolean;
  /** 收拖进来的文件（只有检查里的假外框有，第 33 张工单；正式版的外框在系统那层自己接走）：收完照外框那样发 added */
  takeFiles?(files: TakeFile[]): Promise<void>;
  /** 公众号原版在哪（只有检查里的假外框另给，指向检查里的假原版；正式版是外框认的 himind://page/<编号>/原版.html） */
  pageAddress?(id: number): string;
  /** 会动的网页从哪放（只有检查里的假外框另给，指向检查里的假网页；正式版是 himind-live://…） */
  liveAddress?(address: string): string;
  /** 公众号原版里一段视频的播放地址（只有检查里的假外框另给：检查当场录的一小段；正式版是 himind://files/wxvideo/…） */
  wechatVideoAddress?(id: number, video: string): string;
  /** 原版里的图在窗口里读哪个地址（只有检查里的假外框另给：假原版旁边摆着的图原样读） */
  pageImage?(id: number, src: string): string | null;
  post(message: Outgoing): void;
  /** 只调一次，在发 ready 之前 */
  listen(receive: (raw: unknown) => void): void;
}

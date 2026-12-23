// 导完、取消了右下角那句怎么说（媒体下载第 04 张），和按钮开哪个：导了一条开那一条的文件夹，几条开选的那个文件夹。
// 一条都没导成的说原因、不给按钮；拿不到的图片视频、没导成的几条都说出来。
// 导一个视频的（下载与导出第 04 张）照导出一张图那样说：「已导出到「下载」：@账号 发布日期.mp4」，按钮是「在访达中显示」选中它；
// 设置里的文件夹找不到、退回了「下载」的，前面先说找不到哪个。
// 整条的（待定第 183 张）也说导到哪了：一条「已导出到「下载」：那一条的文件夹」，几条「已导出 3 条到「下载」」；退回「下载」开始导时另说过一句，这里不再说。
import type { ExportState } from '../../bridge';
import { folderName } from './exportPlace';

export interface ExportNote {
  message: string;
  icon: 'check' | 'alert' | 'info' | 'export';
  /** 按钮开哪个；null 是没有这个按钮 */
  open: string | null;
  /** 按钮上写什么：整条的「打开文件夹」，一个视频的「在访达中显示」 */
  action: string;
}

/** 导到哪了（这扇窗口开始导的才知道）：文件夹叫什么（「下载」写「下载」），退回「下载」时先说的那半句 */
export interface ExportWhere {
  name: string;
  fellBack: string | null;
}

export function exportNote(state: ExportState, where: ExportWhere | null = null): ExportNote {
  const { saved, failures, missing, folder, total } = state;
  const open = saved.length === 0 ? null : total === 1 ? saved[0]! : folder;
  const action = state.format === 'video' ? '在访达中显示' : '打开文件夹';
  if (state.phase === 'cancelled') {
    return { message: saved.length ? `已取消导出，已导出的 ${saved.length} 条保留` : '已取消导出', icon: 'info', open, action };
  }
  if (!saved.length) {
    const message = failures.length === 1 ? `导出失败：${failures[0]}` : failures.length ? `${failures.length} 条均导出失败` : '导出失败';
    return { message, icon: 'alert', open: null, action };
  }
  if (state.format === 'video') {
    const file = lastName(saved[0]!);
    const message = where?.fellBack ? `${where.fellBack}：${file}` : `已导出到「${where?.name ?? folderName(folder ?? '')}」：${file}`;
    return { message, icon: 'export', open, action };
  }
  // 整条的（待定第 183 张：原来只说「导出完成」，用户在「下载」里找不到）：说导到哪了——一条写那一条的文件夹叫什么，几条写几条
  const place = where?.name ?? folderName(folder ?? '');
  const done = total === 1 ? `已导出到「${place}」：${lastName(saved[0]!)}` : `已导出 ${saved.length} 条到「${place}」`;
  const parts = [done, ...(missing ? [`${missing} 个文件无法获取`] : []), ...(failures.length ? [`${failures.length} 条导出失败`] : [])];
  return { message: parts.join('，'), icon: missing || failures.length ? 'info' : 'check', open, action };
}

const lastName = (path: string) => path.slice(path.lastIndexOf('/') + 1);

// 工具栏上那条路放不下时，前面几层收成一颗「…」：收几层。

/** 全摊开时量到的：starts 是每一层从哪儿开始，end 是最后一层到哪儿，more 是「…」连着它后面的箭头有多宽 */
export interface CrumbSizes {
  starts: readonly number[];
  end: number;
  more: number;
}

/** 最后两层一直写着：现在在哪儿、上面一层是什么 */
const KEEP = 2;

/** 少收一层是一层：从不收起，一层层收到放得下为止；最后两层放不下的也不收，由它们自己截字 */
export function foldOf({ starts, end, more }: CrumbSizes, room: number): number {
  const most = Math.max(0, starts.length - KEEP);
  for (let fold = 0; fold < most; fold++) {
    if (end - starts[fold]! + (fold ? more : 0) <= room) return fold;
  }
  return most;
}

// 大小怎么写（设置里资料库占多少、一张图约多大，详情里视频每一档约多大）：和访达一样按 1000 进位（访达「显示简介」写的 GB、MB 就是这样算的）。
const UNITS: readonly [string, number][] = [
  ['GB', 1e9],
  ['MB', 1e6],
  ['KB', 1e3],
];

/** 「1.6 GB」「214 MB」「85 KB」；不到 10 的留一位小数（「1.6 GB」），整数的不写「.0」 */
export function sizeText(bytes: number): string {
  for (const [unit, size] of UNITS) {
    if (bytes >= size) {
      const value = bytes / size;
      const shown = value < 10 ? Math.round(value * 10) / 10 : Math.round(value);
      return `${shown} ${unit}`;
    }
  }
  return bytes > 0 ? '不到 1 KB' : '0 KB';
}

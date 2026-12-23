// 文件怎么排（第 33 张工单，照新原型 文件.js 的 sortBtn）：按添加时间（新的在上）或按文件名（A 到 Z，中文按拼音）。
// 工具栏上一颗只放图标的按钮：前面上下两个箭头说这是排序，后面那个是现在怎么排（时钟：按添加时间；A–Z：按文件名），点一下换成另一种，悬停写全。
// 换了排法，各个文件列表（全部、分类、废纸篓）都跟着换；按钮在工具栏、列表照它要，两处读同一份。
import { useSyncExternalStore } from 'react';
import { Capsule, CapButton } from '../../parts';

export type FileSort = 'time' | 'name';

const SORTS: Record<FileSort, { label: string; how: string; icon: 'clock' | 'az' }> = {
  time: { label: '按添加时间', how: '从新到旧', icon: 'clock' },
  name: { label: '按文件名', how: 'A 到 Z，中文按拼音', icon: 'az' },
};

let sort: FileSort = 'time';
const listeners = new Set<() => void>();

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export const useFileSort = () => useSyncExternalStore(subscribe, () => sort);

export function FileSortControl() {
  const now = useFileSort();
  const next: FileSort = now === 'time' ? 'name' : 'time';
  return (
    <Capsule>
      <CapButton
        icon="sort"
        trail={SORTS[now].icon}
        className="file-sort"
        label={`${SORTS[now].label}排序，${SORTS[now].how} · 点按改为${SORTS[next].label}排序`}
        onClick={() => {
          sort = next;
          listeners.forEach((listener) => listener());
        }}
      />
    </Capsule>
  );
}

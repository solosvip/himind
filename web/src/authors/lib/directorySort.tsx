// 作者目录怎么排（工具栏右边的分段切换：按名字、最近收藏、收藏最多）：记在这里，离开目录再回来还是上次选的（新原型 作者目录.js 的 sort）。
// 切换在工具栏上、目录在列表里，两处读同一份。
import { useSyncExternalStore } from 'react';
import { Segmented } from '../../parts';
import type { DirectorySort } from './arrange';

const OPTIONS = [
  { value: 'name', label: '按名字' },
  { value: 'recent', label: '最近收藏' },
  { value: 'most', label: '收藏最多' },
] as const satisfies readonly { value: DirectorySort; label: string }[];

let sort: DirectorySort = 'name';
const listeners = new Set<() => void>();

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export const useDirectorySort = () => useSyncExternalStore(subscribe, () => sort);

export function DirectorySortControl() {
  const value = useDirectorySort();
  return (
    <Segmented
      options={OPTIONS}
      value={value}
      label="作者排序方式"
      onChange={(next) => {
        sort = next;
        listeners.forEach((listener) => listener());
      }}
    />
  );
}

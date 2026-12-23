// 全部来源一起搜的结果里，名字后面写这一条是哪个来源的：小图标和来源的名字（搜索第 08 张）
import { Icon } from '../../icons';
import type { Source } from '../../sources';

export function FromSource({ source }: { source: Source }) {
  return (
    <>
      <Icon name={source.icon} size="sm" />
      <span>{source.name}</span>
    </>
  );
}

// 一个项目的封面，2:1：有存下来的封面用封面，没有的画星图。在墙上、混着排的列表里、点开的那一栏里是同一张。
// 换了封面（GitHub这条线第 09 张）旧的先留着，新的盖着它淡进来；同一处换成画另一个项目时，外面要换 key。
import { useMemo } from 'react';
import type { ShownCategory } from '../../categories';
import { categoryIcon } from '../../categories';
import { Picture } from '../../parts';
import { projectColor } from './projectColor';
import type { ProjectFacts } from './projectFacts';
import { starChart } from './starChart';

export interface ProjectCoverProps {
  project: ProjectFacts;
  /** 放在哪个分类（放了几个的照第一个）：星图的颜色和图标照它 */
  category: ShownCategory | undefined;
  className?: string;
  /** 按意思搜命中的就是封面：框起来 */
  hit?: boolean;
}

export function ProjectCover({ project, category, className, hit }: ProjectCoverProps) {
  const { id, owner, name, cover } = project;
  const color = projectColor(category);
  const icon = category ? categoryIcon(category) : 'github';
  const src = useMemo(() => cover ?? starChart({ id, owner, name, color, icon }), [cover, id, owner, name, color, icon]);
  return <Picture keep className={className} src={src} hit={hit} data-star-chart={cover ? undefined : ''} />;
}

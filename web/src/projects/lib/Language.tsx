// 一个项目的主要语言：GitHub 那种颜色的小圆点和名字。
import { LANGUAGE_COLORS } from './languages';

export const Language = ({ name }: { name: string }) => (
  <span className="project-language">
    <i style={{ background: LANGUAGE_COLORS[name] }} />
    {name}
  </span>
);

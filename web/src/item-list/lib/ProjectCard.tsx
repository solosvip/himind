// GitHub 墙上的一个项目（GitHub这条线第 03 张，样子照用户 2026-12-23 看过的小样）：
// 2:1 的封面（没有的画星图），下面是名字（等宽字）、一句话（最多两行）、一行小字：语言、星数，右边是哪天收的（归档那一页上，取消了星标的写「已取消星标」）。
// 右上角标星、放进分类、更多和别的图墙一样（CardCorner）；选中是封面外面一圈（wallCard.css）。改了这里的样子，cardHeight.ts 里估的高照着改。
import type { Item } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { Marked } from '../../parts';
import { Language, ProjectCover, projectFacts, ProjectLine } from '../../projects';
import { agoText, countText } from '../../shared';
import { CardCorner } from './CardCorner';
import type { RowActions } from './RowButtons';
import './projectCard.css';

export interface ProjectCardProps {
  item: Item;
  now: Date;
  actions: RowActions;
  /** 放在哪个分类（放了几个的照第一个） */
  category: ShownCategory | undefined;
  /** 这一列多宽 */
  width: number;
  marks?: readonly string[];
}

export function ProjectCard({ item, now, actions, category, width, marks }: ProjectCardProps) {
  const project = projectFacts(item);
  return (
    <>
      <div className="card-img">
        <ProjectCover project={project} category={category} />
        <CardCorner item={item} actions={actions} />
      </div>
      <div className="project-name" data-drag-hold="">
        <Marked text={project.name} words={marks} />
      </div>
      <ProjectLine line={project.line} width={width} marks={marks} />
      <div className="card-meta">
        {project.language && <Language name={project.language} />}
        {project.stars !== null && (
          <span className="project-stars">
            <Icon name="star" size="sm" />
            {countText(project.stars)}
          </span>
        )}
        <time className="card-time" dateTime={item.savedAt.toISOString()}>
          {item.archived === 'unstarred' ? '已取消星标' : agoText(item.savedAt, now)}
        </time>
      </div>
    </>
  );
}

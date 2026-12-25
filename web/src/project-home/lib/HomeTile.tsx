// 墙上的一块：剩得越少越大、写得越多（GitHub这条线第 11 张，照搬 HiGitHub 的四档）。
// 平时：封面、名字、那句话；剩得不多：再加一行分类、语言、星数、哪天收的；只剩十来个：再加几行介绍；只剩一个：封面在左、字在右，带两颗按钮。
// 找的时候标黄对上的词；墙上看不出来为什么找到它的，写一行「对上了哪里」。介绍还没写好的写着走到哪了。
import type { CSSProperties } from 'react';
import type { HomeFacts, Item } from '../../bridge';
import { categoryIcon, type ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { CardCorner, type RowActions } from '../../item-list';
import { Button, ListRow, Marked } from '../../parts';
import { Language, projectColor, ProjectCover, projectFacts, ProjectLine } from '../../projects';
import { agoText, countText } from '../../shared';
import type { Hit } from './match';
import type { Box } from './wallLayout';

export interface HomeTileProps {
  item: Item;
  box: Box;
  facts: HomeFacts | undefined;
  hit: Hit | undefined;
  category: ShownCategory | undefined;
  now: Date;
  actions: RowActions;
  leaving: boolean;
  /** 预看别的分类时压暗 */
  dim: boolean;
  /** 选中、点开、右键 */
  row: Record<string, unknown>;
  onOpen(): void;
  onVisit(): void;
}

export function HomeTile({ item, box, facts, hit, category, now, actions, leaving, dim, row, onOpen, onVisit }: HomeTileProps) {
  const project = projectFacts(item);
  const { tier } = box;
  const marks = hit?.pieces, where = hit?.where;
  const state = stateOf(facts);
  const about = facts?.intro?.about;
  const style = { left: box.x, top: box.y, width: box.w, height: box.h, '--cover-w': `${box.coverW}px` } as CSSProperties;
  const place = where && (
    <div className="home-where">
      <b>{where.label}</b>
      <Marked text={where.text} words={marks} />
    </div>
  );
  return (
    <ListRow
      {...row}
      className="note-card home-tile"
      data-tier={tier}
      data-where={where ? '' : undefined}
      data-dim={dim || undefined}
      data-leaving={leaving || undefined}
      aria-hidden={leaving || undefined}
      style={style}
    >
      <div className="card-img">
        <ProjectCover project={project} category={category} />
        <CardCorner item={item} actions={actions} />
      </div>
      <div className="home-text">
        <div className="project-name" data-drag-hold="">
          <Marked text={project.name} words={marks} />
        </div>
        {(tier !== 's' || !state || project.line) && <ProjectLine line={project.line} width={tier === 's' || tier === 'm' ? box.w : undefined} marks={marks} />}
        {(tier === 'l' || tier === 'x') && about && (
          <div className="home-about">
            <Marked text={about} words={marks} />
          </div>
        )}
        {place}
        {(tier !== 's' || (state && !where)) && (
          <div className="home-meta">
            {state ?? (
              <span className="home-kind" style={{ '--tone': projectColor(category) } as CSSProperties}>
                <Icon name={category ? categoryIcon(category) : 'tag'} size="sm" />
                {category?.path ?? '尚未归类'}
              </span>
            )}
            {tier !== 's' && project.language && <Language name={project.language} />}
            {tier !== 's' && project.stars !== null && (
              <span className="project-stars">
                <Icon name="star" size="sm" />
                {countText(project.stars)}
              </span>
            )}
            {tier !== 's' && <time dateTime={item.savedAt.toISOString()}>{agoText(item.savedAt, now)}</time>}
          </div>
        )}
        {tier === 'x' && (
          <div className="home-acts">
            <Button variant="primary" onClick={only(onOpen)}>
              查看详情
            </Button>
            <Button icon="external" onClick={only(onVisit)}>
              在 GitHub 上打开
            </Button>
          </div>
        )}
      </div>
    </ListRow>
  );
}

const only = (run: () => void) => (event: { stopPropagation(): void }) => {
  event.stopPropagation();
  run();
};

/** 介绍写到哪了；写好的、没排上的不写 */
function stateOf(facts: HomeFacts | undefined) {
  if (facts?.state?.phase === 'waiting') return <span className="home-state">等待生成介绍</span>;
  if (facts?.state?.phase !== 'failed') return null;
  return (
    <span className="home-state" data-failed="" title={facts.state.problem ?? undefined}>
      <Icon name="alert" size="sm" />
      未能生成介绍
    </span>
  );
}

// 几个来源混着排的列表里（全部来源一起搜的结果）的一个 GitHub 项目，和推文、文章同一副骨架：头像在左，右边最上面一行是谁、哪个来源、什么时候；
// 下面左边一张小封面，右边名字和那句话。搜到的词都看不见时，下面露出后台给的那句；按意思搜命中的是封面，框起来，是说明书里的图，下面写一行。
// 改了这里的样子，rowHeight.ts 里估的高照着改。
import { useRef } from 'react';
import type { Item, SemanticMedia } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Avatar, Marked } from '../../parts';
import { ProjectCover, projectFacts, ProjectLine } from '../../projects';
import type { Source } from '../../sources';
import { HitNote, hitNote } from '../../tweet';
import { FromSource } from './FromSource';
import { only, type RowActions } from './RowButtons';
import { RowHead } from './RowHead';
import { SearchSnippet, useSnippet } from './SearchSnippet';
import { articleVisible, snippetWanted } from './snippetWanted';
import './projectCard.css';

export interface ProjectRowProps {
  item: Item;
  source: Source;
  now: Date;
  actions: RowActions;
  categories: readonly ShownCategory[];
  marks?: readonly string[];
  hit?: SemanticMedia;
}

export function ProjectRow({ item, source, now, actions, categories, marks, hit }: ProjectRowProps) {
  const project = projectFacts(item);
  const toAuthor = item.authorId ? only(() => actions.author(item)) : undefined;
  const body = useRef<HTMLDivElement>(null);
  const snippet = useSnippet(item, marks, body, snippetWanted(item, marks, articleVisible(item)));
  return (
    <>
      <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="md" data-author-link={toAuthor ? '' : undefined} onClick={toAuthor} />
      <div ref={body} className="item-row-body">
        <RowHead item={item} now={now} actions={actions} categories={categories} at={item.savedAt} toAuthor={toAuthor} after={<FromSource source={source} />}>
          <Marked text={item.authorName} words={marks} />
        </RowHead>
        <div className="project-row">
          <ProjectCover className="project-row-cover" project={project} category={categories[0]} hit={hit?.tile === 0} />
          <div className="project-row-text">
            <div className="project-name" data-drag-hold="">
              <Marked text={project.name} words={marks} />
            </div>
            <ProjectLine line={project.line} marks={marks} />
          </div>
        </div>
        {snippet && <SearchSnippet text={snippet} marks={marks} />}
        {hit && hitNote(hit) && <HitNote hit={hit} />}
      </div>
    </>
  );
}

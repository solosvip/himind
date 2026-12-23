// 文章开头那两行（Reddit 帖子、普通网页的详情）：作者那一行——头像（网页放网站图标）、
// 作者名点了去作者页（还不知道是谁的点不了）、后面「·」隔开的几样（版块、收藏于哪天、约几分钟读完）——下面大标题。
import type { ReactNode } from 'react';
import type { IconName } from '../../icons';
import { Avatar, SiteIcon } from '../../parts';
import './reading.css';

export interface ReadingHeadProps {
  author: { avatar: string | null; name: string; seed: string };
  /** 作者是网站的（网页）：头像的位置放网站图标，没有的放这个来源的图标 */
  siteIcon?: IconName;
  onAuthor?: () => void;
  /** 名字后面「·」隔开的那几样，没有的不写 */
  facts: readonly ReactNode[];
  title: string;
}

export function ReadingHead({ author, siteIcon, onAuthor, facts, title }: ReadingHeadProps) {
  return (
    <>
      <div className="rd-meta" data-author-head="">
        <span className="rd-who">
          {siteIcon ? (
            <SiteIcon src={author.avatar} icon={siteIcon} />
          ) : (
            <Avatar src={author.avatar} name={author.name} seed={author.seed} size="xs" data-content="" />
          )}
          <button type="button" className="rd-src part-focus" disabled={!onAuthor} onClick={onAuthor} data-content="">
            {author.name}
          </button>
        </span>
        {facts.map((fact, n) => (
          <span key={n} className="rd-fact">
            <span className="rd-dot" aria-hidden>
              ·
            </span>
            <span>{fact}</span>
          </span>
        ))}
      </div>
      <h1 className="rd-title" data-content="">
        {title}
      </h1>
    </>
  );
}

// 一条选题写没写过：一颗写着现在是哪种的按钮（点开改）、右边哪天标的或「可能已过时」、写好的发在哪（点开那个网页）。列表和它自己那一页都用。
import { useEffect, useRef } from 'react';
import type { Idea, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { dateText } from '../../shared';
import { linkSite } from '../../sources';
import { openIdeaPanel, takeDraft } from './IdeaPanel';
import { ideaLabel } from './ideaWords';
import './idea.css';

export function IdeaMark({ shell, id, idea }: { shell: WindowShell; id: string; idea: Idea }) {
  const button = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    const draft = takeDraft(id);
    if (draft !== null && button.current) openIdeaPanel(shell, button.current, { id, idea }, draft);
    // 只在刚画出来的时候看一眼
  }, []);
  return (
    <span className="kb-idea">
      <button
        ref={button}
        type="button"
        className="kb-idea-state part-focus"
        aria-label={`状态：${ideaLabel(idea.state)}`}
        aria-haspopup="dialog"
        data-idea={id}
        onClick={(event) => openIdeaPanel(shell, event.currentTarget, { id, idea })}
      >
        {ideaLabel(idea.state)}
        <Icon name="chevronD" size="sm" />
      </button>
      {idea.late ? <span>可能已过时</span> : idea.at && <time>{dateText(new Date(idea.at), new Date())}</time>}
    </span>
  );
}

export function IdeaLink({ shell, url }: { shell: WindowShell; url: string }) {
  const site = linkSite(url);
  return (
    <button type="button" className="kb-idea-link part-focus" title={url} aria-label={`在浏览器中打开：${site.name}`} onClick={() => shell.openLink(url)}>
      <Icon name={site.icon} size="sm" />
      <span>{site.name}</span>
    </button>
  );
}

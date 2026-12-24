// 知识库的一条（第 34 张工单，新原型 知识库.js 的 entryBody、detail，样式-知识库.css「条目」）：
// 最上面一行条目类型、分类、收录于、更新于；长文的大标题、标签；「来源：…  回到原文 ›」一整条能点（收藏已经删了的只写着、点不了）；
// 一圈细边的「摘要」；正文是 MD（markdown 模块照 Obsidian 的写法排，认知时间线是正文最后那张表）；最后「相关」一条一行，点了打开那一条。
// 够宽时左边是目录（toc 模块，和 MD 文件同一套）：摘要、正文里的各节和小标题、相关。进知识库第 3 步的预览也画这一块（preview：不能点去别处）。
// 正文里的双链（[[条目名]]）按标题找知识库里的条目，找到就打开它。
import { useMemo } from 'react';
import type { Kb, KbFull, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { MarkdownBody, parseMarkdown, type MarkdownLinks } from '../../markdown';
import { showToast, Tag } from '../../parts';
import { jumpToSection, TocLayout, type TocItem } from '../../toc';
import { dayText } from './dayText';
import { typeIcon } from './typeIcon';
import './kb.css';

export interface KbEntryViewProps {
  shell: Shell;
  entry: KbFull;
  kb: Kb | null;
  /** 点「回到原文」：那条收藏的编号 */
  onSource?(item: number): void;
  /** 点相关的一条、正文里的双链 */
  onOpenEntry?(id: number): void;
  /** 进知识库第 3 步里的预览：不带目录、点不了去别处 */
  preview?: boolean;
}

const ABSTRACT = 'kb-abstract';
const RELATED = 'kb-related';

export function KbEntryView({ shell, entry, kb, onSource, onOpenEntry, preview = false }: KbEntryViewProps) {
  const doc = useMemo(() => parseMarkdown(entry.body), [entry.body]);
  const now = new Date();
  const byTitle = (title: string) => kb?.entries.find((one) => one.title === title);
  const links: MarkdownLinks = {
    url: (url) => shell.openLink(url),
    noteFound: (name) => byTitle(name) !== undefined,
    note: (name) => {
      const found = byTitle(name);
      if (found && onOpenEntry && !preview) onOpenEntry(found.id);
      else if (!found) showToast(`知识库中尚无「${name}」条目`, { icon: 'library' });
    },
    section: (id, label) => (id ? jumpToSection(id) : showToast(`此条目中没有「${label}」一节`, { icon: 'toc' })),
    copy: (text) => {
      shell.copyText(text);
      showToast('已复制', { icon: 'copy' });
    },
  };
  const related = entry.related.flatMap((id) => kb?.entries.find((one) => one.id === id) ?? []);
  const source = entry.source;
  const body = (
    <article className="kb-entry" data-preview={preview || undefined}>
      <div className="en-top">
        <Tag icon={typeIcon(entry.type)}>{entry.type}</Tag>
        <span>{entry.dir}</span>
        <span>{`收录于 ${dayText(entry.addedOn, now)}`}</span>
        {entry.updatedOn !== entry.addedOn && <span>{`更新于 ${dayText(entry.updatedOn, now)}`}</span>}
      </div>
      <h1 className="en-title" data-content="">
        {entry.title}
      </h1>
      {entry.tags.length > 0 && (
        <div className="en-tags">
          {entry.tags.map((tag) => (
            <span key={tag}>{`#${tag}`}</span>
          ))}
        </div>
      )}
      {source &&
        (source.item !== null && onSource && !preview ? (
          <button type="button" className="en-source part-focus" onClick={() => onSource(source.item!)}>
            <Icon name="link" size="md" />
            <span className="en-source-label">
              来源：<b>{source.label}</b>
            </span>
            <span className="en-muted">回到原文</span>
            <Icon name="chevronR" size="md" />
          </button>
        ) : (
          <div className="en-source" data-static="">
            <Icon name="link" size="md" />
            <span className="en-source-label">
              来源：<b>{source.label}</b>
            </span>
          </div>
        ))}
      <div className="en-abstract" id={`sec-${ABSTRACT}`}>
        <div className="en-abstract-label">摘要</div>
        <p data-content="">{entry.abstract}</p>
      </div>
      <MarkdownBody doc={doc} links={links} />
      <section className="en-related" id={`sec-${RELATED}`}>
        <h2>相关</h2>
        {related.length ? (
          <div className="en-rel-list">
            {related.map((one) => (
              <button key={one.id} type="button" className="en-rel part-focus" disabled={preview || !onOpenEntry} onClick={() => onOpenEntry?.(one.id)}>
                <Tag icon={typeIcon(one.type)}>{one.type}</Tag>
                <span className="en-rel-title">{one.title}</span>
                <Icon name="chevronR" size="md" />
              </button>
            ))}
          </div>
        ) : (
          <p className="en-muted">尚无相关条目。入库时 AI 会提出候选，经你同意后添加。</p>
        )}
      </section>
    </article>
  );
  if (preview) return body;
  const items: TocItem[] = [{ t: '摘要', id: ABSTRACT, lv: 1 }, ...doc.toc, { t: '相关', id: RELATED, lv: 1 }];
  return (
    <TocLayout items={items}>
      <div className="detail-col toc-main">{body}</div>
    </TocLayout>
  );
}

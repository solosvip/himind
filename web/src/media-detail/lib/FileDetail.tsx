// 文件的详情（自己拖进来的 PDF、MD，第 1 段第 33 张工单，照新原型 文件.js 的 detail、样式-文件.css）：
// 头上是类型角标、标题、文件名和大小（标题就是文件名时不再写一遍）、几页、添加于哪天；正文下面是处理到哪了那一行（item-info）。
// PDF：「一句话看懂」，下面一页一页往下看——每页和上面的标题一样宽，是一张白纸、靠一圈阴影从纸上显出来；真文件交给系统的 PDF 预览直接显示。
// MD：照 Obsidian 的写法排成阅读页（markdown 模块），够宽时左边有目录（toc 模块，和以后的知识库同一套），正文自己就从摘要说起，不另放「一句话看懂」。
// 原件丢了、坏了而备份里有（电脑上的文件第 05 张）：标题下面写「本机文件已丢失」、给「从备份恢复」（右键里也有）；PDF 的那几页放不出来，不放。
// MD 里的链接：网址用浏览器打开；「#某一节」滑过去；双链按文件名打开收过的那篇（没收过、在废纸篓里的淡一些，点了说一声）。
import { useEffect, useMemo } from 'react';
import type { Item, Shell } from '../../bridge';
import { ItemInfo, type ItemInfoProps } from '../../item-info';
import { holdBackup, restoreEntries, RestoreAction } from '../../media-files';
import { MarkdownBody, parseMarkdown, TITLE_ID, type MarkdownLinks } from '../../markdown';
import { addContextEntries, FileBadge, localLostLabel, showToast } from '../../parts';
import { dateText } from '../../shared';
import { jumpToSection, TocLayout, type TocItem } from '../../toc';
import { PdfFrame } from './PdfFrame';
import { useMedia } from './useMedia';
import './fileDetail.css';

export interface FileDetailProps {
  item: Item;
  shell: Shell;
  /** 详情下面那一块 himind 信息 */
  info: ItemInfoProps;
  /** 双链指向的那篇：按文件名（不带 .md）在收过的文件里找；没收过是 undefined */
  findFile(name: string): Item | undefined;
  /** 点了双链、收过的那篇：打开它 */
  onOpenFile(item: Item): void;
}

/** 去掉后缀的文件名 */
const bare = (name: string) => name.replace(/\.[^.]+$/, '');

export function FileDetail({ item, shell, info, findFile, onOpenFile }: FileDetailProps) {
  const state = useMedia(shell, item.id);
  const media = state.phase === 'ready' ? state.media : null;
  const facts = item.file;
  const name = facts?.name ?? item.lead;
  const md = media?.kind === 'md' ? media.text : null;
  const doc = useMemo(() => (md === null ? null : parseMarkdown(md)), [md]);
  // 交给 media-files 记着：点了「从备份恢复」的样子、右键有没有这一项都照它
  const backup = media && media.kind !== 'video' ? (media.backup ?? null) : null;
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const lost = backup?.original ? (
    <div className="file-lost" role="group" onContextMenu={(event) => addContextEntries(event, restoreEntries(item.id, {}))}>
      <span>{localLostLabel(backup.damaged)}</span>
      <RestoreAction item={item.id} backup={backup} />
    </div>
  ) : null;
  const title = doc?.title ?? bare(name);
  const below = <ItemInfo {...info} />;
  // 搜不到里面的字（扫描件、加了密码）、只取了前面一部分：后台写好的一句，放在标题下面
  const trouble = media && media.kind !== 'video' && media.trouble ? <p className="file-note">{media.trouble}</p> : null;
  const pages = facts?.pages ?? null;
  // 标题下面那一行：文件名（和标题一样时不写）、大小、几页、添加于哪天
  const added = `添加于 ${dateText(item.savedAt, new Date())}`;
  const lineFacts = [title === bare(name) ? null : name, facts?.size, pages ? `${pages} 页` : null, added].filter(Boolean);
  const head = (
    <div className="file-head" id={`sec-${TITLE_ID}`}>
      <FileBadge ext={facts?.ext ?? ''} big />
      <div className="file-head-text">
        <h1 className="file-title" data-content="">
          {title}
        </h1>
        <div className="file-facts">
          {lineFacts.map((one) => (
            <span key={one} className="file-fact" data-content={one === name ? '' : undefined}>
              {one}
            </span>
          ))}
        </div>
      </div>
    </div>
  );
  const links: MarkdownLinks = {
    url: (url) => shell.openLink(url),
    noteFound: (target) => {
      const found = findFile(target.split('/').pop() ?? target);
      return Boolean(found && !found.trashed);
    },
    note: (target) => {
      const short = target.split('/').pop() ?? target;
      const found = findFile(short);
      if (found && !found.trashed) return onOpenFile(found);
      showToast(found ? `「${found.file ? bare(found.file.name) : found.lead}」在废纸篓中，放回后点此处即可打开` : `尚未添加笔记「${short}」，拖入后点此处即可打开`, { icon: 'doc' });
    },
    section: (id, label) => (id ? jumpToSection(id) : showToast(`此文件中没有「${label}」一节`, { icon: 'toc' })),
    copy: (text) => {
      shell.copyText(text);
      showToast('已复制', { icon: 'copy' });
    },
  };
  if (doc) {
    const items: TocItem[] = [{ t: title, id: TITLE_ID, lv: 1 }, ...doc.toc];
    return (
      <TocLayout items={items}>
        <div className="detail-col toc-main">
          <article className="file-detail" data-kind="md">
            {head}
            {trouble}
            {lost}
            <MarkdownBody doc={doc} links={links} />
            {below}
          </article>
        </div>
      </TocLayout>
    );
  }
  const pdf = media?.kind === 'pdf' ? media : null;
  return (
    <div className="detail-col">
    <article className="file-detail" data-kind="pdf" data-phase={state.phase}>
      {head}
      {trouble}
      {lost}
      {pdf && facts?.summary && (
        <div className="file-abstract">
          <div className="file-abstract-label">一句话概括</div>
          <p data-content="">{facts.summary}</p>
        </div>
      )}
      {lost ? null : pdf?.view ? (
        <PdfFrame src={pdf.view} title={name} />
      ) : (
        pdf && (
          <div className="pdf-pages">
            {pdf.pages.map((page, k) => (
              <div key={k} className="pdf-page" data-content="">
                <div className="pdf-h">{page[0]}</div>
                {page.slice(1).map((text, j) => (
                  <p key={j}>{text}</p>
                ))}
                <div className="pdf-no">{`${k + 1} / ${pdf.pageCount}`}</div>
              </div>
            ))}
            {pdf.pageCount > pdf.pages.length && <div className="pdf-more">{`另有 ${pdf.pageCount - pdf.pages.length} 页未显示`}</div>}
          </div>
        )
      )}
      {state.phase === 'failed' && <p className="file-failed">无法读取文件：{state.message}</p>}
      {below}
    </article>
    </div>
  );
}

// 普通网页的「正文」（网页这条线第 02 张；从 WebDetail 分出来）：开头和 Reddit 帖子一样是 ReadingHead（网站图标、网站名点了去这个
// 网站的页，后面作者、发布于哪天、收藏于哪天、约几分钟读完；网页没写的作者、时间不写），下面是存下来的正文（内容.md 排出来），
// 再下面 himind 信息。没存下原版的上面说一句为什么；没认出正文的（看板、应用这类）说一句当前是整页看得见的字。
// 外文的开头下面有一行「翻译」（第 06 张，和 Reddit 详情那一行一样；只在「正文」里，「原版」不动）：翻好了标题和正文换成中文。
import { useEffect, useMemo, useState } from 'react';
import type { Item, Result, SavedArticle, Shell } from '../../bridge';
import type { IconName } from '../../icons';
import { ItemInfo, type ItemInfoProps } from '../../item-info';
import { MarkdownBody, parseMarkdown } from '../../markdown';
import { articleLinks } from '../../original-page';
import { Button } from '../../parts';
import { ReadingHead, readingMinutes } from '../../reading';
import { dateText } from '../../shared';
import { useRootTranslation } from '../../tweet-detail';

export interface WebTextProps {
  item: Item;
  shell: Shell;
  /** 后台回的「存下了什么」；还没回是 null */
  answer: Result<SavedArticle> | null;
  /** 网站没有图标时放的（来源的图标） */
  siteIcon: IconName;
  info: ItemInfoProps;
  /** 这一条的 内容.md 在哪（信息表用） */
  onAuthor?: () => void;
  onOpen(): void;
  /** 没选翻译模型时提示条上的「打开设置」 */
  onPickModel?: () => void;
}

/** 等翻译那一份最多这么久，过了先画原文 */
const LATE_MS = 200;
/** 原版上回为什么没存成（后台的 PagePack.Problem） */
const PROBLEMS: Readonly<Record<string, string>> = {
  too_big: '此网页过大（超过 60 MB），未保存原版',
  not_packed: 'Chrome 未能打包此网页，未保存原版',
  unreadable: '无法读取 Chrome 打包的网页，未保存原版',
};

export function WebText({ item, shell, answer, siteIcon, info, onAuthor, onOpen, onPickModel }: WebTextProps) {
  const saved = answer?.ok ? answer.value : null;
  const text = saved?.text ?? null;
  const translation = useRootTranslation(shell, item, onPickModel);
  const article = translation.translated?.article ?? null;
  // 译文照详情里按段分好的正文拼：和原文一样第一行是大标题（排版时当整篇标题拿走，开头那里已经画了）
  const chinese = article ? [`# ${article.title}`, ...article.blocks.flatMap((block) => ('text' in block ? [block.text] : []))].join('\n\n') : null;
  const shownText = chinese ?? text;
  const doc = useMemo(() => (shownText === null ? null : parseMarkdown(shownText)), [shownText]);
  const links = useMemo(() => articleLinks(shell), [shell]);
  const [late, setLate] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setLate(true), LATE_MS);
    return () => clearTimeout(timer);
  }, []);
  // 翻过的那一份到之前先空着（平常一眨眼），免得正文先闪一下外文
  if (translation.loading && !late) return null;
  const now = new Date();
  const missing = saved && !saved.original ? (PROBLEMS[saved.page?.problem ?? ''] ?? '未保存原版') : null;
  const note = !answer
    ? null
    : !answer.ok
      ? `无法读取正文：${answer.message}`
      : text === null
        ? '未保存正文'
        : saved?.page?.recognized === false
          ? '未识别出正文，当前显示整页可见的文字'
          : null;
  return (
    <article className="reading web-detail">
      <ReadingHead
        author={{ avatar: item.avatar, name: item.authorName, seed: item.authorHandle }}
        siteIcon={siteIcon}
        onAuthor={onAuthor}
        facts={[
          saved?.page?.byline,
          saved?.page?.published && `发布于 ${dateText(saved.page.published, now)}`,
          `收藏于 ${dateText(item.savedAt, now)}`,
          text && `约 ${readingMinutes(text)} 分钟读完`,
        ].filter(Boolean)}
        title={article?.title ?? translation.original?.article?.title ?? item.article?.title ?? item.lead}
      />
      {translation.line}
      {(missing || note) && (
        <div className="web-note" role="status">
          {missing && (
            <p>
              {missing}
              <Button variant="plain" size="sm" onClick={onOpen}>
                打开原文
              </Button>
            </p>
          )}
          {note && <p>{note}</p>}
        </div>
      )}
      {doc && <MarkdownBody doc={doc} links={links} />}
      {answer && info.proc && (
        <div className="web-info">
          <ItemInfo {...info} />
        </div>
      )}
    </article>
  );
}

// 普通网页的详情：点开先看原版（网页这条线第 03 张，original-page 的 WebOriginal），工具栏上「原版 | 正文」切换（WebViewSwitch）。
// 正文在 WebText.tsx。会动的网页点开就自己动（WebLive）；从知识库点一句原话过来的看定格的那一版：动的那一版里是网站自己的程序，标不了黄。
// 存下了什么要问后台（original-page 的 useSavedArticle），平常一眨眼就回来，先空着，免得正文的开头闪一下再换成原版；
// 过了一会儿还没回来（后台在忙）先画正文的开头。
import { useEffect, useLayoutEffect, useState } from 'react';
import type { Item, Shell } from '../../bridge';
import type { IconName } from '../../icons';
import { holdBackup } from '../../media-files';
import { ItemInfo } from '../../item-info';
import { usePageTexts, useSavedArticle, WebLive, WebOriginal } from '../../original-page';
import { setWebView, useWebView } from './webView';
import { WebText } from './WebText';
import './webDetail.css';

export interface WebDetailProps {
  item: Item;
  shell: Shell;
  /** 网站没有图标时放的（来源的图标） */
  siteIcon: IconName;
  /** 点了网站名：去这个网站的页 */
  onAuthor?: () => void;
  /** 在浏览器里打开原网页 */
  onOpen(): void;
  /** 没选翻译模型时去设置 */
  onPickModel?: () => void;
  /** 从搜索结果点开时搜的词，或者知识库点过来的一句原话（quoted）：原版里照它标黄（正文里的归详情自己标） */
  marks?: readonly string[];
  quoted?: boolean;
}

/** 问后台存下了什么，过了这么久还没回来就先画正文的开头 */
const LATE_MS = 200;

export function WebDetail({ item, shell, siteIcon, onAuthor, onOpen, onPickModel, marks, quoted }: WebDetailProps) {
  const answer = useSavedArticle(shell, item);
  const saved = answer?.ok ? answer.value : null;
  const text = saved?.text ?? null;
  // 只在备份里的图：「从备份恢复」照这份定（和公众号一样交给 media-files）
  const backup = saved?.backup ?? null;
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const view = useWebView();
  const both = saved !== null && saved.original && text !== null;
  useLayoutEffect(() => {
    setWebView(both ? 'page' : null);
    return () => setWebView(null);
  }, [both]);
  const [late, setLate] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setLate(true), LATE_MS);
    return () => clearTimeout(timer);
  }, []);
  const pictureText = usePageTexts(shell, item);
  const below = pictureText && <ItemInfo pictureText={pictureText} />;
  if (!answer && !late) return null;
  if (saved?.page?.live && view !== 'text' && !(quoted && saved.original)) {
    return <WebLive item={item} shell={shell} address={saved.page.live} />;
  }
  if (saved?.original && view !== 'text') {
    return <WebOriginal item={item} shell={shell} onOpen={onOpen} backup={backup} below={below} marks={marks} quoted={quoted} />;
  }
  return (
    <WebText
      item={item}
      shell={shell}
      answer={answer}
      siteIcon={siteIcon}
      onAuthor={onAuthor}
      onOpen={onOpen}
      onPickModel={onPickModel}
      below={below}
    />
  );
}

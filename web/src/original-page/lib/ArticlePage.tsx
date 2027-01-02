// 公众号文章的详情（公众号这条线第 18 张，样子照第 12 张小样）：平时就是原版那个框（OriginalPage）。
// 原版没存下、读不出来时换成正文（ArticleText）；上面一行浅色的字只在有事要说时才有：没有原版、付费文章只存了试读部分（第 07 张）。
// 存下了什么要问后台（shell.savedArticle），只在备份里的图也在这一份里（待定第 154 张）。没等它就先装原版：绝大多数都有原版，问到没有再换，后台没回话时也照样看得到原版。
// 原版里的视频转到哪了也在这一份里（第 25 张，2026-12-17 用户定「和推文一样放信息表那一行」）：画成「视频文字」那一行交给下面的信息表（below），
// 点了时间在原版里放那一段、从那一秒起（OriginalPage 的 seek）；没有原版、换成正文时没处放，点了不动。
// 放起来以后卡片里正在说的那一句跟着亮（待定第 177 张，和推文一样只亮、不跟着滚）：原版里的视频是 himind 的播放器盖在那一块上放的
// （FrameVideo），照视频编号找那一块里的 <video>（编号各段不一样，换篇时上一篇还留着一会儿也认不错）；没在放、没盖上时不亮。
import { useEffect, useMemo, useState, type ReactNode } from 'react';
import type { ArticleVideo } from '../../bridge';
import { holdBackup } from '../../media-files';
import { Button } from '../../parts';
import { useVideoTexts, videoClock, type PlayClock } from '../../transcript';
import type { PageSeek } from './FrameVideo';
import { ArticleText } from './ArticleText';
import { useSavedArticle } from './useSavedArticle';
import { OriginalPage, type OriginalPageProps } from './OriginalPage';
import { usePageTexts } from './usePageTexts';

export type ArticlePageProps = Omit<OriginalPageProps, 'above' | 'below' | 'backup' | 'links' | 'seek'> & {
  /** 原版下面那块（详情下面那一块 himind 信息），交进去「图片文字」「视频文字」两行（没有能认的图、能转的视频是 null） */
  below?(texts: { pictureText: ReactNode; videoText: ReactNode }): ReactNode;
  /** 视频文字没设好服务时点「打开设置」 */
  onSettings?(): void;
};

const NO_VIDEOS: readonly ArticleVideo[] = [];

export function ArticlePage({ item, shell, onOpen, below, onSettings, marks, quoted }: ArticlePageProps) {
  // 没问成的当还没问到：先看原版
  const answer = useSavedArticle(shell, item);
  const saved = answer?.ok ? answer.value : null;
  const missing = saved !== null && !saved.original;
  const videos = saved?.videos ?? NO_VIDEOS;
  const [seek, setSeek] = useState<PageSeek | null>(null);
  const onSeek = (file: string, second: number) => {
    const one = videos.find((video) => video.file === file);
    if (one) setSeek({ video: one.video, second });
  };
  const clockOf = useMemo(() => {
    const made = new Map<string, PlayClock>();
    const find = (file: string) => {
      const video = videos.find((one) => one.file === file)?.video;
      return video ? document.querySelector<HTMLVideoElement>(`.original-video[data-video="${CSS.escape(video)}"] video`) : null;
    };
    return (file: string) => made.get(file) ?? made.set(file, videoClock(() => find(file))).get(file)!;
  }, [videos]);
  // 文字稿里有要标的字的那张卡片自己展开
  const videoText = useVideoTexts(shell, item.id, videos, { onSettings, onSeek, marks, clockOf });
  const pictureText = usePageTexts(shell, item);
  // 只在备份里的图（待定第 154 张）：「从备份恢复」照这份定（和推文详情一样交给 media-files）
  const backup = saved?.backup ?? null;
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const open = (
    <Button variant="plain" size="sm" onClick={onOpen}>
      打开原文
    </Button>
  );
  const notes: ReactNode[] = [];
  if (missing) notes.push(<Note key="missing" text={saved.text === null ? '未保存原版和正文' : '未保存原版，当前显示正文'} action={open} />);
  if (saved?.trial) notes.push(<Note key="trial" text="付费文章，仅保存了试读部分" action={missing ? null : open} />);
  const above = notes.length > 0 ? notes : undefined;
  const info = below?.({ pictureText, videoText });
  if (!missing) {
    return (
      <OriginalPage
        item={item}
        shell={shell}
        onOpen={onOpen}
        above={above}
        below={info}
        backup={backup}
        links={saved?.links}
        seek={seek}
        marks={marks}
        quoted={quoted}
      />
    );
  }
  return (
    <>
      <div className="original-above">{above}</div>
      <ArticleText item={item} shell={shell} text={saved.text} below={info} />
    </>
  );
}

function Note({ text, action }: { text: string; action: ReactNode }) {
  return (
    <span className="original-note" role="status">
      {text}
      {action}
    </span>
  );
}

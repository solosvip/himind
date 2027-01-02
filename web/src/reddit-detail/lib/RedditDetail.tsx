// Reddit 帖子的详情（Reddit这条线第 02 张；样子是第 01 张用户在问答台 628f 选的 A：先放原帖和评论，外文点「翻译」）：
// 作者那一行和大标题照阅读页（reading 模块的 ReadingHead：头像、作者名点了去作者页 · 版块 · 收藏于哪天 · 约几分钟读完）；
// 帖子标签一颗灰胶囊；图和视频放在标题和原帖之间，和 Reddit 一样（RedditMedia）；原帖用 markdown 模块排；链接帖下面一行它指向的网址；
// 再下面「翻译」那一行、数字那一行（RedditStats）、视频的「文字稿」（和抖音一样，transcript 模块），
// 最后评论区一层层往里缩（RedditComments）。要详情、翻译、图和视频的下载导出、复制、只在备份里的、删评论那一层借推文详情的（usePostFrame）。
// 详情要到之前照列表里那一行先画（标题、原帖开头的字，图按原尺寸占好位置），要到了接着画，上面的不动。
import { useCallback, useMemo, useRef } from 'react';
import type { Item, SemanticMedia, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { ItemInfo } from '../../item-info';
import type { MarkdownLinks } from '../../markdown';
import { showToast } from '../../parts';
import { showPicture, usePictureTexts } from '../../picture-text';
import { ReadingHead, readingMinutes } from '../../reading';
import { dateText } from '../../shared';
import { TranscriptSection, useTranscribeActions, videoClock } from '../../transcript';
import { playFrom, shortLink, videoOf } from '../../tweet';
import { postFromItem, TranslateLine, usePostFrame } from '../../tweet-detail';
import { RedditComments } from './RedditComments';
import { RedditMarkdown } from './RedditMarkdown';
import { RedditMedia } from './RedditMedia';
import { RedditStats } from './RedditStats';
import { bodyMarkdown } from './redditText';
import './redditDetail.css';

export interface RedditDetailProps {
  item: Item;
  shell: Shell;
  /** 点了作者名：去作者页 */
  onAuthor?: () => void;
  /** 去设置「AI 功能」：给翻译选模型、给视频转文字选用什么转 */
  onPickModel?: () => void;
  /** 从按意思搜的结果点开的：命中的那张图、那一秒 */
  hit?: SemanticMedia;
}

export function RedditDetail({ item, shell, onAuthor, onPickModel, hit }: RedditDetailProps) {
  const frame = usePostFrame(shell, item, onPickModel, hit);
  const { state, shown, open } = frame;
  const box = useRef<HTMLElement>(null);
  const stored = shown?.root ?? provisional(item, state.phase !== 'loading');
  const post = shown && frame.translating ? frame.translating.view(stored) : stored;
  const facts = stored.reddit ?? null;
  const body = useMemo(() => bodyMarkdown(post.article), [post.article]);
  const video = stored.media.find((one) => one.video)?.video ?? null;
  const act = useTranscribeActions(shell, item.id, video !== null, onPickModel);
  // 文字稿跟着放到哪亮：照帖子里那个视频自己的时间（视频在原处放，不停在顶上，只亮不跟着滚）
  const file = video?.file ?? null;
  const clock = useMemo(() => videoClock(() => (box.current && file ? videoOf(file, box.current) : null)), [file]);
  const copy = useCallback(
    (text: string) => {
      shell.copyText(text);
      showToast('已复制', { icon: 'copy' });
    },
    [shell],
  );
  // 帖子里没有双链、也没有可以滑过去的目录：点了不做什么
  const links = useMemo<MarkdownLinks>(() => ({ url: open, noteFound: () => false, note: () => {}, section: () => {}, copy }), [open, copy]);
  const pictureText = usePictureTexts(shell, item.id, (one) => void showPicture(box.current, one));
  const where = facts?.board ?? item.article?.where;
  return frame.wrap(
    <article ref={box} className="reddit-detail" data-phase={state.phase}>
      <ReadingHead
        author={{ avatar: stored.avatar, name: stored.authorName, seed: stored.authorHandle }}
        onAuthor={onAuthor}
        facts={[where, `收藏于 ${dateText(item.savedAt, new Date())}`, shown && `约 ${readingMinutes(body)} 分钟读完`].filter(Boolean)}
        title={post.article?.title ?? item.lead}
      />
      {facts?.flair && (
        <span className="rdd-flair" data-content="">
          {facts.flair}
        </span>
      )}
      <RedditMedia post={post} item={item} shell={shell} backup={shown?.backup ?? null} onOpen={open} />
      {body && <RedditMarkdown className="rdd-body" text={body} links={links} />}
      {facts?.link && (
        <a
          className="rdd-link part-focus"
          href={facts.link}
          title={facts.link}
          onClick={(event) => {
            event.preventDefault();
            open(facts.link!);
          }}
        >
          <Icon name="link" size="md" />
          {/* 转帖（第 07 张）写原帖在哪个版块，点了打开原帖 */}
          <span data-content="">{facts.crosspost ? `转自 ${facts.crosspost}` : shortLink(facts.link)}</span>
        </a>
      )}
      <TranslateLine post={stored} />
      <RedditStats post={stored} ratio={facts?.upvoteRatio ?? null} />
      {video && (
        <div className="rdd-trans">
          <TranscriptSection
            key={item.id}
            file={video.file}
            transcript={video.transcript}
            act={act}
            clock={clock}
            inPlace
            onSettings={onPickModel}
            onSeek={(second) => void (box.current && playFrom(video.file, second, box.current))}
          />
        </div>
      )}
      <ItemInfo pictureText={pictureText} />
      {shown && <RedditComments key={shown.id} comments={shown.comments} links={links} onOpen={open} onDelete={frame.removeComments} />}
      {state.phase === 'failed' && <p className="rdd-note">无法读取原帖和评论：{state.message}</p>}
    </article>,
  );
}

/** 详情要到之前：照列表里那一行先画标题、原帖开头的字（后台给的摘要），图按原尺寸占好位置 */
function provisional(item: Item, useThumbs: boolean) {
  const post = postFromItem(item, useThumbs);
  const summary = item.article?.summary ?? '';
  const blocks = summary ? [{ kind: 'markdown' as const, text: summary }] : [];
  return { ...post, text: '', article: { title: item.article?.title ?? item.lead, cover: null, blocks } };
}

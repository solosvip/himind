// 推文详情（第 1 段第 10 张工单；照新原型 推特-详情.js 的 tweetDetail、样式-推特.css「推文详情」「评论区」那几段）：
// 作者一行、正文、配图一张张往下排、长文、引用的那条、日期和互动数一行；下面推文串（一条连续的线）、评论区（作者说话的那几段展开，别人的收起）。
// 详情要到之前照列表里那一行先画（作者、正文、互动数，图按原尺寸占好位置），要到了接着画推文串和评论，上面的不动。
// 只存了链接、待补全的（第 24 张）：全文的位置写和列表里同一句说明，下面「在浏览器打开原帖」。
// 推文串下面是「视频文字」那一行（item-info 模块）；分类、为什么收、复制路径在详情最底下那一条里，由外壳画。
// 点最上面的头像、名字去作者页（onAuthor，第 14 张；还不知道是谁的没有）。
// 删评论（第 11 张）在评论区（Replies）：立即彻底删，提示条说删了几条；没删成说为什么。
// 翻译（第 23 张）：外文的正文下面一行「翻译」（TranslateLine，状态在 useTranslate）；没选翻译用的模型时提示条带「去设置」（onPickModel）。
// 视频（媒体下载第 03 张）在窗口里放，鼠标移上去能另下一档（videoDownload）；转文字（视频转文字第 01 张，useTranscribe）在属性表的「视频文字」那一行（待定第 29 张），没设好服务也是「去设置」（onPickModel）。
// 从按意思搜的结果点开（hit，搜索第 07 张）：命中的那张图、那个视频框起来，滚到它（只滚一回），视频从那一秒放（tweet 模块的 focus.ts）。
// 长文里作者贴的代码块右上角「复制」（待定第 27 张）：经 CopyContext（copyText.ts）交给外框放进剪贴板，提示条说「已复制」。
// 上面要详情、翻译、下载、复制、只在备份里的、搜到的那张图、删评论这一层在 postFrame（Reddit 帖子的详情也用它），这里只管怎么排。
import { useRef } from 'react';
import type { Item, SemanticMedia, Shell } from '../../bridge';
import { ItemInfo } from '../../item-info';
import { Avatar, Button } from '../../parts';
import { showPicture, usePictureTexts } from '../../picture-text';
import { PENDING_NOTE, pendingTitle } from '../../shared';
import { PostBody } from './PostBody';
import { postFromItem } from './postFromItem';
import { usePostFrame } from './postFrame';
import { Replies } from './Replies';
import { Thread } from './Thread';
import { TimeRow } from './TimeRow';
import { useTranscribe } from './useTranscribe';
import './tweetDetail.css';

export interface TweetDetailProps {
  item: Item;
  shell: Shell;
  onAuthor?: () => void;
  /** 去设置「AI 功能」那一页：给「外文翻译」选模型、给视频转文字选用什么转 */
  onPickModel?: () => void;
  /** 从按意思搜的结果点开的：命中的那张图、那一秒 */
  hit?: SemanticMedia;
  /** 从关键词搜索的结果点开时搜的词：视频文字稿里有它的那张卡片自己展开（标黄是详情那一栏统一画的，待定第 44 张） */
  marks?: readonly string[];
}

export function TweetDetail({ item, shell, onAuthor, onPickModel, hit, marks }: TweetDetailProps) {
  const frame = usePostFrame(shell, item, onPickModel, hit);
  const { state, open } = frame;
  const detail = state.phase === 'ready' ? state.detail : null;
  const article = useRef<HTMLElement>(null);
  const videoText = useTranscribe(shell, item.id, frame.shown, article, onPickModel, marks);
  const pictureText = usePictureTexts(shell, item.id, (one) => void showPicture(article.current, one));
  if (item.needsCompletion) return <Pending item={item} onOpen={open} />;
  const root = detail?.root ?? postFromItem(item, state.phase !== 'loading');
  return frame.wrap(
    <article ref={article} className="tweet-detail" data-phase={state.phase}>
      <header className="td-head" data-author-head="">
        <Avatar
          src={root.avatar}
          name={root.authorName}
          seed={root.authorHandle}
          size="md"
          data-content=""
          data-author-link={onAuthor ? '' : undefined}
          onClick={onAuthor}
        />
        <div className="td-who" data-content="">
          <div className="td-name" data-author-link={onAuthor ? '' : undefined} onClick={onAuthor}>
            {root.authorName}
          </div>
          <div className="tweet-detail-author">@{root.authorHandle}</div>
        </div>
      </header>
      <PostBody post={root} main onOpen={open} />
      <TimeRow post={root} />
      {detail && detail.thread.length > 0 && <Thread posts={detail.thread} onOpen={open} />}
      <ItemInfo videoText={videoText} pictureText={pictureText} />
      {detail && <Replies key={detail.id} comments={detail.comments} onOpen={open} onDelete={frame.removeComments} />}
      {state.phase === 'failed' && <p className="td-note">无法读取推文串和评论：{state.message}</p>}
    </article>,
  );
}

function Pending({ item, onOpen }: { item: Item; onOpen(url: string): void }) {
  return (
    <article className="tweet-detail" data-phase="pending">
      <header className="td-head">
        <Avatar src={null} name={item.authorHandle || 'X'} seed={item.authorHandle} icon={item.authorHandle ? undefined : 'link'} size="md" />
        <div className="td-who">
          <div className="td-name tweet-detail-author">{pendingTitle(item.authorHandle)}</div>
        </div>
      </header>
      <p className="tweet-detail-text tweet-detail-pending">{PENDING_NOTE}</p>
      <div className="td-actions">
        <Button icon="external" onClick={() => onOpen(item.url)}>
          在浏览器打开原帖
        </Button>
      </div>
    </article>
  );
}

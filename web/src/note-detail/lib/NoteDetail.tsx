// 图文的详情（小红书、Instagram，第 1 段第 32 张工单，照新原型 图文.js 的 detail、样式-卡片.css「小红书、Instagram 详情」）：
// 上面图片轮播（Carousel），下面作者一行（头像、名字点了去作者页；「打开原文」只在工具栏放一颗）、标题、正文（#话题淡一档）、
// 收藏于哪天 · 点赞数，下面是处理到哪了那一行（item-info），再下面收藏时存下的评论（作者自己回的标「作者」）。
// 两种排法（新原型 图文两种排法.js）：详情宽得下「图一栏 + 字一栏 + 三道留白」（note-img-w + note-side-w + 3 × detail-gutter）时左右排——图在左、字在右，两栏一样高
// （高按第一张图的比例，最高到白块底下留一截：量出来写在 --note-room），右边一栏自己上下滑，图和页面都不动；宽不下时图在上、铺满这一栏的宽，字在下。
// 要到之前照卡片先画（标题、第一张图），要到了换上全部的图、正文和评论。
// 视频笔记（小红书这条线第 06 张）：图那个位置换成视频（NoteVideo），照视频详情停在顶上跟着缩；不左右排，铺满窗口时也是视频在上、字在下
// （2026-12-16 用户在小样里选「和抖音、视频文件一样」）。
// 视频笔记的视频文字（小红书这条线第 08 张，2026-12-17 用户定和抖音一样当正文）：himind 信息下面、评论上面一块「文字稿」（transcript 模块的
// TranscriptSection，和抖音的视频详情同一份）：没转的点「转写」，转好了整份露着，点时间从那一秒放。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode, type RefObject } from 'react';
import type { Item, NoteImage, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { ItemInfo, type ItemInfoProps } from '../../item-info';
import { holdBackup } from '../../media-files';
import { Avatar, tokenPx } from '../../parts';
import { countText, dateText } from '../../shared';
import type { Source } from '../../sources';
import { TranscriptSection, useTranscribeActions, videoClock } from '../../transcript';
import { saveName } from '../../viewer';
import { Carousel } from './Carousel';
import { NoteVideo, videoRatio } from './NoteVideo';
import { useNote } from './useNote';
import './noteDetail.css';

export interface NoteDetailProps {
  item: Item;
  shell: Shell;
  source: Source | undefined;
  /** 详情下面那一块 himind 信息 */
  info: ItemInfoProps;
  onAuthor?: () => void;
  /** 转文字的服务、校对和翻译的模型没设好时「去设置」 */
  onSettings?: () => void;
}

/** 图那一块的比例夹在 3:4 和 4:3 之间（Reddit 帖子里几张图那一块还照它，图文的详情不用了） */
export const frameRatio = (first: { width: number; height: number } | undefined) => (first ? Math.max(3 / 4, Math.min(4 / 3, first.width / first.height)) : 3 / 4);

/** 图文详情里图那一块的比例就是眼下这张图自己的（待定第 182 张）：宽不变、高跟着每一张，不留灰边；不知道多大的当 3:4 */
const ownRatio = (one: { width: number; height: number } | undefined) => (one && one.width > 0 && one.height > 0 ? one.width / one.height : 3 / 4);

export function NoteDetail({ item, shell, source, info, onAuthor, onSettings }: NoteDetailProps) {
  const state = useNote(shell, item.id);
  const note = state.phase === 'ready' ? state.note : null;
  const cover = item.note?.cover;
  // 要到之前先画卡片上那张（不知道叫什么、当它在本机）
  const images: readonly NoteImage[] = note?.images ?? (cover ? [{ ...cover, file: null, state: 'done', live: null }] : []);
  const video = note?.video ?? null;
  const isVideo = video !== null || Boolean(item.note?.video);
  // 翻到第几张（换一条从第一张起）：图那一块的高照它
  const [shown, setShown] = useState({ item: item.id, at: 0 });
  const at = shown.item === item.id ? Math.min(shown.at, Math.max(0, images.length - 1)) : 0;
  const ratio = isVideo ? videoRatio(video ?? images[0]) : ownRatio(images[at]);
  const root = useRef<HTMLElement>(null);
  const fit = useSideBySide(root);
  const side = fit.side && !isVideo;
  // 拖进来的图片（本机的）：没有作者、没有网上的原文，存图就照文件名
  const local = source?.local === true;
  const names = images.map((one, k) =>
    local ? (one.file ?? item.lead).replace(/\.\w+$/, '') : saveName(item.authorHandle, item.publishedAt, k + 1, images.length),
  );
  // 只在备份里的图、视频（待定第 163 张）：交给 media-files，右键菜单在点的那一刻照它判有没有「从备份恢复」
  const backup = note?.backup ?? null;
  const restore = useMemo(() => ({ item: item.id, backup }), [item.id, backup]);
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const look = { '--r': ratio.toFixed(4), ...(fit.room === null ? {} : { '--note-room': `${fit.room}px`, '--note-top': `${fit.top}px` }) } as CSSProperties;
  const act = useTranscribeActions(shell, item.id, video !== null, onSettings);
  // 文字稿跟着上面停着的视频放到哪亮
  const clock = useMemo(() => videoClock(() => root.current?.querySelector('video')), []);
  /** 点时间线里的时间：上面停着的视频从那一秒放 */
  const seek = (second: number) => {
    const v = root.current?.querySelector('video');
    if (!v) return;
    v.currentTime = second;
    void v.play().catch(() => {});
  };
  return (
    <article
      ref={root}
      className="note-detail"
      data-side={side || undefined}
      data-video={isVideo || undefined}
      data-phase={state.phase}
      style={look}
    >
      {isVideo ? (
        <NoteVideo
          key={item.id}
          shell={shell}
          item={item.id}
          video={video}
          cover={images[0] ?? null}
          ratio={ratio}
          tone={source?.id ?? ''}
          label={item.note?.title ?? item.lead}
          name={saveName(item.authorHandle, item.publishedAt, 1, 1, '视频')}
          restore={restore}
        />
      ) : (
        images.length > 0 && (
          <Carousel
            key={item.id}
            images={images}
            ratio={ratio}
            follow
            onShow={(k) => setShown({ item: item.id, at: k })}
            names={names}
            tone={source?.id ?? ''}
            shell={shell}
            restore={restore}
          />
        )
      )}
      <div className="note-side">
        {!local && (
          <div className="note-author" data-author-head="">
            <button type="button" className="note-av part-focus" disabled={!onAuthor} onClick={onAuthor} aria-label={`前往 ${item.authorName} 的作者页`}>
              <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="md" data-content="" />
            </button>
            <button type="button" className="note-name part-focus" disabled={!onAuthor} onClick={onAuthor} data-content="">
              {item.authorName}
            </button>
          </div>
        )}
        <h1 className="note-title" data-content="">
          {item.note?.title ?? item.lead}
        </h1>
        {note && note.text && (
          <div className="note-text" data-content="">
            {topics(note.text)}
          </div>
        )}
        <div className="note-meta">
          <span>收藏于 {dateText(item.savedAt, new Date())}</span>
          {item.note?.likes != null && (
            <span className="note-likes">
              <Icon name="like" size="md" />
              {countText(item.note.likes)}
            </span>
          )}
        </div>
        <ItemInfo {...info} />
        {video && (
          <div className="note-trans">
            <TranscriptSection
              key={item.id}
              file={video.file}
              transcript={video.transcript}
              act={act}
              onSettings={onSettings}
              onSeek={seek}
              clock={clock}
            />
          </div>
        )}
        {note && note.comments.length > 0 && (
          // 评论不搜（待定第 44 张），从搜索结果点开时也不标黄
          <section className="note-cmts" data-no-hits="">
            <h2 className="note-cmts-h">{`共 ${note.comments.length} 条评论`}</h2>
            {note.comments.map((one, k) => (
              <div key={k} className="note-cmt">
                <Avatar src={one.self ? item.avatar : one.avatar} name={one.self ? item.authorName : one.name} seed={one.self ? item.authorHandle : one.name} size="md" data-content="" />
                <div className="note-cmt-body">
                  <div className="note-cmt-name">
                    <span data-content="">{one.self ? item.authorName : one.name}</span>
                    {one.self && <span className="note-self">作者</span>}
                  </div>
                  <div className="note-cmt-text" data-content="">
                    {one.text}
                  </div>
                  <div className="note-cmt-meta">
                    <span data-content="">{one.time}</span>
                    {one.likes != null && (
                      <span className="note-likes">
                        <Icon name="like" size="md" />
                        {countText(one.likes)}
                      </span>
                    )}
                  </div>
                </div>
              </div>
            ))}
          </section>
        )}
        {state.phase === 'failed' && <p className="note-failed">无法读取正文和评论：{state.message}</p>}
      </div>
    </article>
  );
}

/** 正文里的 #话题 淡一档 */
function topics(text: string): ReactNode[] {
  return text.split(/(#[^\s#]+)/g).map((part, k) => (part.startsWith('#') ? <span key={k} className="note-topic">{part}</span> : part));
}

/** 详情那一栏宽得下左右两栏就左右排：铺满、拖分隔线、拖窗口时跟着换。
 *  room：左右排时右边那一栏最高多高（从栏顶到滚动区底边，底下留 detail-gutter）；top：右边那一栏停在哪（从滚动区去掉上面留白的内边量起；图比窗口高时整页滚、字停在这）；
 *  上下排时都用不着（视频笔记的视频多高归 PinnedStage 管） */
function useSideBySide(root: RefObject<HTMLElement | null>): { side: boolean; room: number | null; top: number } {
  const [state, setState] = useState<{ side: boolean; room: number | null; top: number }>({ side: false, room: null, top: 0 });
  useLayoutEffect(() => {
    const el = root.current;
    const pane = el?.closest<HTMLElement>('.scroller');
    if (!el || !pane) return;
    const wide = tokenPx('--note-img-w') + tokenPx('--note-side-w') + 3 * tokenPx('--detail-gutter');
    const fit = () => {
      const side = pane.clientWidth >= wide;
      const top = el.getBoundingClientRect().top - pane.getBoundingClientRect().top + pane.scrollTop + parseFloat(getComputedStyle(el).paddingTop);
      const room = side ? Math.max(0, Math.floor(pane.clientHeight - top - tokenPx('--detail-gutter'))) : null;
      // 停住的 top 从滚动区的内边（去掉它自己上面那截留白）量起：浏览器量 sticky 照的是这条线，不是滚动区的外沿
      const at = Math.round(top - pane.clientTop - parseFloat(getComputedStyle(pane).paddingTop));
      setState((was) => (was.side === side && was.room === room && was.top === at ? was : { side, room, top: at }));
    };
    fit();
    const watch = new ResizeObserver(fit);
    watch.observe(pane);
    return () => watch.disconnect();
  }, [root]);
  return state;
}

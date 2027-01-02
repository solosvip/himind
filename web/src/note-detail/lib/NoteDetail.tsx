// 图文的详情（小红书、Instagram，第 1 段第 32 张工单，照新原型 图文.js 的 detail、样式-卡片.css「小红书、Instagram 详情」）：
// 上面图片轮播（Carousel），下面作者一行（头像、名字点了去作者页；「打开原文」只在工具栏放一颗）、标题、正文（#话题淡一档）、
// 收藏于哪天 · 点赞数，下面收藏时存下的评论（NoteComments）。
// 两种排法（新原型 图文两种排法.js）：详情宽得下「图一栏 + 字一栏 + 三道留白」（note-img-w + note-side-w + 3 × detail-gutter）时左右排——图在左、字在右，两栏一样高
// （高按第一张图的比例，最高到白块底下留一截：量出来写在 --note-room），右边一栏自己上下滑，图和页面都不动；宽不下时图在上、铺满这一栏的宽，字在下。
// 要到之前照卡片先画（标题、第一张图），要到了换上全部的图、正文和评论。
// 视频笔记（小红书这条线第 06 张）：图那个位置换成视频（NoteVideo），照视频详情停在顶上跟着缩；不左右排，铺满窗口时也是视频在上、字在下
// （2026-12-16 用户在小样里选「和抖音、视频文件一样」）。
// 哔哩哔哩的专栏（哔哩哔哩这条线第 07 张，2026-12-24 用户定）不这么排：后台多给一份图夹在段落中间的正文（body），照它排成一篇文章（ColumnDetail）。
// 转发的动态（哔哩哔哩这条线第 11 张）也不这么排：后台多给一份原动态（original），先是转发的话、下面框着原动态（ForwardNote）。
// 视频笔记的视频文字（小红书这条线第 08 张，2026-12-17 用户定和抖音一样当正文）：收藏于哪天下面、评论上面一块「文字稿」（transcript 模块的
// TranscriptSection，和抖音的视频详情同一份）：没转的点「转写」，转好了整份露着，点时间从那一秒放。
// 几张里夹着的视频（Instagram这条线第 07 张）是附带的，不当正文：同一个位置一行「视频文字」，和推文、公众号一样（useClipTexts）；图里的字在它上面一行（picture-text）。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type RefObject } from 'react';
import type { Item, NoteImage, Shell } from '../../bridge';
import { ItemInfo } from '../../item-info';
import { holdBackup } from '../../media-files';
import { tokenPx } from '../../parts';
import { showPicture, usePictureTexts } from '../../picture-text';
import type { Source } from '../../sources';
import { TranscriptSection, useTranscribeActions, videoClock } from '../../transcript';
import { saveName } from '../../viewer';
import { Carousel } from './Carousel';
import { ColumnDetail } from './ColumnDetail';
import { ForwardNote } from './ForwardNote';
import { NoteComments } from './NoteComments';
import type { NoteRestore } from './noteLost';
import { noteHeadline } from './noteHeadline';
import { NoteAuthor, NoteMeta, NoteText, ownRatio } from './NoteParts';
import { NoteVideo, videoRatio } from './NoteVideo';
import { useClipTexts } from './useClipTexts';
import { useNote, type NoteState } from './useNote';
import './noteDetail.css';

export interface NoteDetailProps {
  item: Item;
  shell: Shell;
  source: Source | undefined;
  onAuthor?: () => void;
  /** 转文字的服务、校对和翻译的模型没设好时「去设置」 */
  onSettings?: () => void;
  /** 从搜索结果点开时搜的词：夹着的视频的文字稿里有它，那张卡片自己展开 */
  marks?: readonly string[];
}

/** 图那一块的比例夹在 3:4 和 4:3 之间（Reddit 帖子里几张图那一块还照它，图文的详情不用了） */
export const frameRatio = (first: { width: number; height: number } | undefined) => (first ? Math.max(3 / 4, Math.min(4 / 3, first.width / first.height)) : 3 / 4);

/** 等着认是不是专栏最多这么久，过了先照图文画（和网页的正文等译文一样） */
const LATE_MS = 200;

export function NoteDetail(props: NoteDetailProps) {
  const { item, shell, source, onAuthor } = props;
  const state = useNote(shell, item.id);
  const note = state.phase === 'ready' ? state.note : null;
  // 只在备份里的图、视频（待定第 163 张）：交给 media-files，右键菜单在点的那一刻照它判有没有「从备份恢复」
  const backup = note?.backup ?? null;
  const restore = useMemo(() => ({ item: item.id, backup, expires: source?.expires }), [item.id, backup, source]);
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const [late, setLate] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setLate(true), LATE_MS);
    return () => clearTimeout(timer);
  }, []);
  // 动态和专栏在列表里分不出来：详情到之前先空着（平常一眨眼），免得专栏先闪一下「图在上、字在下」
  if (source?.id === 'bili' && state.phase === 'loading' && !late) return null;
  if (note && note.body !== null) return <ColumnDetail item={item} note={note} body={note.body} shell={shell} onAuthor={onAuthor} restore={restore} />;
  if (note?.original) return <ForwardNote item={item} note={note} original={note.original} shell={shell} onAuthor={onAuthor} restore={restore} />;
  return <PictureNote {...props} state={state} restore={restore} />;
}

function PictureNote({ item, shell, source, onAuthor, onSettings, marks, state, restore }: NoteDetailProps & { state: NoteState; restore: NoteRestore }) {
  const note = state.phase === 'ready' ? state.note : null;
  const cover = item.note?.cover;
  // 要到之前先画卡片上那张（不知道叫什么、当它在本机）
  const images: readonly NoteImage[] = note?.images ?? (cover ? [{ ...cover, file: null, state: 'done', live: null, video: null }] : []);
  const video = note?.video ?? null;
  const title = item.note?.title ?? item.lead;
  const isVideo = video !== null || Boolean(item.note?.video);
  // 翻到第几张（换一条从第一张起）：图那一块的高照它
  const [shown, setShown] = useState({ item: item.id, at: 0 });
  const at = shown.item === item.id ? Math.min(shown.at, Math.max(0, images.length - 1)) : 0;
  const ratio = isVideo ? videoRatio(video ?? images[0]) : ownRatio(images[at]);
  const root = useRef<HTMLElement>(null);
  const fit = useSideBySide(root);
  // 左图右字要有图：没有图的动态还是一栏，停在正中
  const side = fit.side && !isVideo && images.length > 0;
  // 拖进来的图片（本机的）：没有作者、没有网上的原文，存图就照文件名
  const local = source?.local === true;
  // 没起标题的，正文自己就是标题；图片的名字、没读到正文的照写
  const headline = !local && (note || state.phase === 'loading') ? noteHeadline(title, note?.text ?? null) : title;
  const names = images.map((one, k) =>
    local ? (one.file ?? item.lead).replace(/\.\w+$/, '') : saveName(item.authorHandle, item.publishedAt, k + 1, images.length, one.video ? '视频' : undefined),
  );
  const look = {
    '--r': ratio.toFixed(4),
    '--note-screen': `${fit.screen}px`,
    ...(fit.side ? { '--note-room': `${fit.screen}px`, '--note-top': `${fit.top}px` } : {}),
  } as CSSProperties;
  const act = useTranscribeActions(shell, item.id, video !== null, onSettings);
  // 文字稿跟着上面停着的视频放到哪亮
  const clock = useMemo(() => videoClock(() => root.current?.querySelector('video')), []);
  const clips = useClipTexts(shell, item.id, images, root, { onSettings, marks });
  const pictureText = usePictureTexts(shell, item.id, (one) => void showPicture(root.current, one));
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
          label={title}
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
            flip={clips.flip}
          />
        )
      )}
      <div className="note-side">
        {!local && <NoteAuthor item={item} onAuthor={onAuthor} />}
        {headline !== null && (
          <h1 className="note-title" data-content="">
            {headline}
          </h1>
        )}
        {note && note.text && <NoteText text={note.text} />}
        <NoteMeta item={item} />
        <ItemInfo videoText={clips.row} pictureText={pictureText} />
        {video && (
          <div className="note-trans">
            <TranscriptSection
              key={item.id}
              file={video.file}
              transcript={video.transcript}
              silent={video.silent}
              act={act}
              onSettings={onSettings}
              onSeek={seek}
              clock={clock}
            />
          </div>
        )}
        {note && (
          <NoteComments
            comments={note.comments}
            total={note.total}
            author={{ name: item.authorName, avatar: item.avatar, seed: item.authorHandle, mark: source?.id === 'bili' ? 'UP 主' : '作者' }}
            shell={shell}
            restore={restore}
          />
        )}
        {state.phase === 'failed' && <p className="note-failed">无法读取正文和评论：{state.message}</p>}
      </div>
    </article>
  );
}

/** 详情那一栏宽得下左右两栏就左右排：铺满、拖分隔线、拖窗口时跟着换。
 *  screen：从栏顶到滚动区底边还有多高（底下留 detail-gutter）：左右排时右边那一栏最高这么高，几张里夹着的视频也最高这么高，播放条才在一屏里；
 *  top：右边那一栏停在哪（从滚动区去掉上面留白的内边量起；图比窗口高时整页滚、字停在这），上下排时用不着（视频笔记的视频多高归 PinnedStage 管） */
function useSideBySide(root: RefObject<HTMLElement | null>): { side: boolean; screen: number; top: number } {
  const [state, setState] = useState({ side: false, screen: 0, top: 0 });
  useLayoutEffect(() => {
    const el = root.current;
    const pane = el?.closest<HTMLElement>('.scroller');
    if (!el || !pane) return;
    const wide = tokenPx('--note-img-w') + tokenPx('--note-side-w') + 3 * tokenPx('--detail-gutter');
    const fit = () => {
      const side = pane.clientWidth >= wide;
      const top = el.getBoundingClientRect().top - pane.getBoundingClientRect().top + pane.scrollTop + parseFloat(getComputedStyle(el).paddingTop);
      const screen = Math.max(0, Math.floor(pane.clientHeight - top - tokenPx('--detail-gutter')));
      // 停住的 top 从滚动区的内边（去掉它自己上面那截留白）量起：浏览器量 sticky 照的是这条线，不是滚动区的外沿
      const at = Math.round(top - pane.clientTop - parseFloat(getComputedStyle(pane).paddingTop));
      setState((was) => (was.side === side && was.screen === screen && was.top === at ? was : { side, screen, top: at }));
    };
    fit();
    const watch = new ResizeObserver(fit);
    watch.observe(pane);
    return () => watch.disconnect();
  }, [root]);
  return state;
}

// 详情里推文自己的图（照新原型 推特.js 的 media(imgs, big)）：不裁，每张铺满这一栏、按原比例整张显示，多张一张接一张往下排。
// 图下好之前按原图的宽高占好位置（浅灰），下好了淡入、不跳；没下成写一句原因（下次打开 himind 会自己再下，设置里也能重试）。
// 动图（X 的小段 MP4）原地循环放，没声音；开了「减少动态效果」不自己放，点一下放、再点停。
// 视频：X 给了各档地址的（媒体下载第 03 张）在窗口里直接放，用 himind 自己的播放器（VideoCell）；
// 以前存的、没有各档地址的照旧是封面加播放标记，点了在浏览器里打开 X 上的这条。
// 下好了的图片整张盖一颗看不见的按钮，点了看大图（view，第 20 张工单；哪几张能看由看大图那边说），右键多「看大图」「存原尺寸图片」（view.entries）。
// 不下载的（媒体下载第 01 张）从原网站拿来显示，动图也从原网站放；原网站拿不到的画白底灰字的替换图（lost.ts），不写「没下成」。
// 从按意思搜的结果点开的（focus.ts，搜索第 07 张）：命中的那一格框起来、第一次画出来时滚到它，视频从那一秒开始放。
// 只在备份里的（备份整理第 10 张，view.restore）：替换图上字下面一颗「从备份恢复」；本机的打不开的也画替换图，写「本机文件已丢失」。
// 视频那一格不再整块去 X，「在 X 上查看」和「从备份恢复」并排。
import { useState, type ReactNode } from 'react';
import type { DetailMedium, DetailVideo } from '../../bridge';
import { addContextEntries, LOCAL_LOST_LABEL, Picture, reducedMotion, type MenuEntry } from '../../parts';
import { isFocused, scrollToFocus, useMediaFocus } from './focus';
import { detailLost } from './lost';
import { PlayMark } from './PlayMark';
import type { Shown } from './TweetMedia';
import { VideoCell, WatchButton, WatchOnX, type VideoActions } from './VideoCell';
import './tweet.css';

/** 详情里一张：多了下没下好、没下成的原因、视频去哪看 */
export interface StackShown extends Shown {
  /** 图片/ 里的文件名（从搜索结果点开时照它认命中的那张，focus.ts） */
  file?: string | null;
  state: DetailMedium['state'];
  error: string | null;
  /** 视频：去 X 上看的地址 */
  link: string | null;
  /** 视频本身（媒体下载第 03 张）：有它就在窗口里放 */
  video?: DetailVideo | null;
}

/** 尺寸不知道时照 16:9 占位 */
const ratioOf = (one: Shown) => (one.width > 0 && one.height > 0 ? one.width / one.height : 16 / 9);

/** 看大图：can 说这一张能不能看，open 打开（第几张、点的那颗按钮：和这张图一样大，从它放大出来，关掉以后焦点回到它） */
export interface StackView {
  can(one: StackShown): boolean;
  open(media: number, from: HTMLElement): void;
  /** 这一张上点右键多的几项（看大图、存原尺寸图片，待定第 48 张）；不给就只出这一条的菜单 */
  entries?(media: number, from: HTMLElement): readonly MenuEntry[];
  /** 只在备份里的（备份整理第 10 张）；不给就没有「从备份恢复」 */
  restore?: StackRestore;
}

/** 从备份恢复：替换图上那一行（extra 是同一行再放的），视频上点右键多的那一项；这一格不在备份里是 null、空的 */
export interface StackRestore {
  action(one: StackShown, extra?: ReactNode): ReactNode | null;
  entries(one: StackShown): readonly MenuEntry[];
}

export function MediaStack({ media, onOpen, view, videoActions }: { media: readonly StackShown[]; onOpen(url: string): void; view?: StackView; videoActions?: VideoActions }) {
  const focus = useMediaFocus();
  if (media.length === 0) return null;
  return (
    <>
      <div className="tw-media tw-media-stack">
        {media.map((one, n) => {
          const hit = isFocused(focus, one);
          return (
          <div
            key={n}
            ref={hit ? (cell) => scrollToFocus(focus, cell) : undefined}
            className="tw-media-cell"
            data-kind={one.kind}
            data-state={one.state}
            data-picture={one.kind === 'image' ? (one.file ?? undefined) : undefined}
            data-video={one.video?.state}
            data-hit={hit || undefined}
            style={{ aspectRatio: String(ratioOf(one)) }}
          >
            {one.kind === 'video' && one.video ? (
              <VideoCell
                one={one}
                video={one.video}
                actions={videoActions}
                onOpen={onOpen}
                start={hit ? focus?.second : null}
                restore={view?.restore && { action: view.restore.action(one, watch(one, onOpen)), entries: () => view.restore!.entries(one) }}
              />
            ) : (
              <Cell one={one} onOpen={onOpen} restore={view?.restore} />
            )}
            {view?.can(one) && (
              <button
                type="button"
                className="tw-media-zoom part-focus"
                aria-label="查看大图"
                onClick={(event) => view.open(n, event.currentTarget)}
                onContextMenu={view.entries && ((event) => addContextEntries(event, view.entries!(n, event.currentTarget)))}
              />
            )}
          </div>
          );
        })}
      </div>
    </>
  );
}

/** 视频那一格替换图上和「从备份恢复」并排的「在 X 上查看」 */
const watch = (one: StackShown, onOpen: (url: string) => void) =>
  one.kind === 'video' && one.link ? <WatchButton link={one.link} onOpen={onOpen} /> : undefined;

function Cell({ one, onOpen, restore }: { one: StackShown; onOpen(url: string): void; restore?: StackRestore }) {
  // 去 X 看的视频封面：拿得到封面的照旧整块去 X（封面在、只是从原网站拿不来的少见，那时「从备份恢复」在不了链接里面）
  const action = restore && (one.kind !== 'video' || one.src === null) ? restore.action(one, watch(one, onOpen)) : null;
  const lostLabel = detailLost(one) ?? (action ? LOCAL_LOST_LABEL : undefined);
  if (one.kind === 'clip' && one.src) return <Clip src={one.src} lostLabel={lostLabel} action={action} />;
  const picture = <Picture src={one.src} edge={false} lostLabel={lostLabel} action={action} />;
  const note = one.state === 'failed' && (
    <span className="tw-media-note" role="note">
      {one.kind === 'video' ? '视频封面下载失败' : one.kind === 'clip' ? '动图下载失败' : '图片下载失败'}
      {one.error ? `：${one.error}` : ''}
    </span>
  );
  const link = one.link;
  if (one.kind === 'video' && link && !action) {
    return (
      <WatchOnX link={link} onOpen={onOpen}>
        {picture}
        {note}
        {!(lostLabel && !one.src) && <PlayMark />}
      </WatchOnX>
    );
  }
  return (
    <>
      {picture}
      {note}
      {one.kind === 'clip' && <span className="tw-media-badge">GIF</span>}
    </>
  );
}

/** 从原网站放的动图放不出来（有 lostLabel 的）：换成替换图 */
function Clip({ src, lostLabel, action }: { src: string; lostLabel?: string; action?: ReactNode }) {
  const [still] = useState(reducedMotion);
  const [broken, setBroken] = useState(false);
  if (broken && lostLabel) return <Picture src={null} edge={false} lostLabel={lostLabel} action={action} />;
  return (
    <>
      <video
        className="tw-clip"
        src={src}
        muted
        loop
        playsInline
        autoPlay={!still}
        aria-label="动图"
        onError={() => setBroken(true)}
        onClick={(event) => {
          const video = event.currentTarget;
          if (video.paused) void video.play();
          else video.pause();
        }}
      />
      <span className="tw-media-badge">GIF</span>
    </>
  );
}

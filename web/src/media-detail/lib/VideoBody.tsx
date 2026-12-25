// 视频的详情（抖音、哔哩哔哩、YouTube 和自己拖进来的本机视频，第 1 段第 33 张工单，照新原型 视频.js 的 detail、样式-卡片.css「视频详情」）这一份怎么排；
// YouTube 的在它上面多翻译、数字那一行（YouTubeDetail 交进来的 text），挑哪一份在 VideoDetail。
// 上面播放区（往下滚时停在工具栏下面、跟着缩，PinnedStage）；标题；信息行（平台的：头像、作者名点了去作者页、平台、收藏于哪天、时长；
// 本机的：类型、大小、时长、添加于哪天——文件名就是上面的标题，不再写一遍）；简介；
// 资料库记着的平台视频（抖音）播放器「⋯」和右键里有单独下载、删除已下载的、导出（抖音这条线第 03 张，useVideoFile）；
// 文字稿（点一句跳到那里）。
// 资料库记着的平台视频（抖音）的文字稿是转文字转出来的（抖音这条线第 07 张，transcript 模块的 TranscriptSection）：没转的点「转写」，
// 转到哪了跟着详情变，转好了是整份（校对稿｜时间线），点时间从那一秒放；本机的视频也一样（声音取自收进来的那份），原型样例照旧一句一句。
// 播放区：本机的文件、后台给了能放的地址的平台视频（抖音）用 himind 自己的播放器放（player 模块，按视频自己的比例）；
// 别的平台视频先放封面，点了用浏览器打开原视频播；哔哩哔哩的下到本机以后也用 himind 自己的播放器放（哔哩哔哩这条线第 06 张），
// 没下时封面上右键能下载，在下、没下成、原视频没有了各在封面和信息行下面写明（MissingVideo）。本机的文件后台给不出（被移走、删掉了，或后台没开）时放封面，点了说为什么播不了；
// 苹果系统放不了的格式，播放区写明、下面一颗「用默认程序打开」。本机视频的原件就是资料库里唯一一份，不给下载、删除、导出那几项。
// 文字稿点一句：本机的跳到那里接着播；平台的用浏览器打开、从那一句开始（YouTube、哔哩哔哩认网址里的时间，抖音从头）。
// YouTube（YouTube这条线第 05 张）：后台给了嵌着放的地址（本机中转页）的，播放区嵌 YouTube 官方的播放器直接放（YouTubeFrame），
// 文字稿点一句叫它跳过去；YouTube 不给放的那一回换回封面、写「去 YouTube 看」（点了在浏览器里放），没联网的写「联网后才能放」（点了再试一回）。
// 文字稿是存下的字幕；没有字幕的照别的平台出「转写」（第 08 张：头一回问要不要先下 YouTube 工具，答应了临时下声音来转）。
// 哔哩哔哩（哔哩哔哩这条线第 08 张）登录着存的文字稿也是字幕，没带来的在「转写」下面写明为什么（uncaptioned）；
// 多集的在浏览器里打开、跳到某一秒照这一集自己的地址（link）。
// 没下到本机的点封面，在播放区里嵌哔哩哔哩官方的播放器马上放、只有 360P（第 07 张，useOnlinePlayer、OnlineFrame、OnlineNote），点文字稿的一句从那一秒放；
// 多集的在信息行下面列出每一集，点一集换过去，没下的先下、下完接着放（useEpisodes、Episodes）。
// 放不出来（待定第 163 张，useVideoRestore）：原网站的换成「原视频已不可访问」，本机的只在备份里写「本机文件已丢失」、下面一颗「从备份恢复」。
import { Fragment, useMemo, useRef, useState, type ReactNode } from 'react';
import type { Item, Shell, VideoPart } from '../../bridge';
import { Icon } from '../../icons';
import { TranscriptSection, useTranscribeActions, videoClock } from '../../transcript';
import { addContextEntries, Avatar, Button, localLostLabel, Picture, showToast, type MenuEntry } from '../../parts';
import { exportItems } from '../../media-files';
import { VideoPlayer } from '../../player';
import { clockText, dateText } from '../../shared';
import type { Source } from '../../sources';
import { BiliCounts } from './BiliCounts';
import { Episodes } from './Episodes';
import { MissingVideo } from './MissingVideo';
import { OnlineFrame } from './OnlineFrame';
import { OnlineNote } from './OnlineNote';
import { openFile } from './openFile';
import { useEpisodes, useSeenEpisode } from './useEpisodes';
import { useMedia } from './useMedia';
import { useOnlinePlayer } from './useOnlinePlayer';
import { useVideoFile } from './useVideoFile';
import { useVideoRestore } from './useVideoRestore';
import { useYouTubeEmbed, type YouTubePhase } from './useYouTubeEmbed';
import { YouTubeFrame } from './YouTubeFrame';
import { PinnedStage } from './PinnedStage';
import { uncaptionedText } from './uncaptionedText';
import { seconds, timedUrl } from './videoTime';
import './videoDetail.css';

export interface VideoDetailProps {
  item: Item;
  shell: Shell;
  source: Source | undefined;
  onAuthor?: () => void;
  /** 转文字的服务、校对和翻译的模型没设好时「去设置」 */
  onSettings?: () => void;
}

/** 平台给的那几段字换成什么（YouTube：翻成中文时是译文），简介下面多出什么 */
export interface VideoText {
  /** 标题；还没要到详情是 null，照列表里那一张写 */
  title: string | null;
  /** 简介的译文（一段一段）；没翻、看原文时是 null，照后台给的简介 */
  summary: string | null;
  /** 简介下面、文字稿上面多出来的（「翻译」那一行、数字那一行） */
  after: ReactNode;
}

export function VideoBody({ item, shell, source, onAuthor, onSettings, text }: VideoDetailProps & { text?: VideoText }) {
  const picked = useSeenEpisode(item.id);
  const state = useMedia(shell, item.id, picked[0]);
  const media = state.phase === 'ready' && state.media.kind === 'video' ? state.media : null;
  const facts = item.video;
  const local = source?.local === true;
  // 正式版的本机视频（电脑上的文件第 01 张）：没有能放的地址是苹果系统放不了这种格式
  const unsupported = local && !shell.preview && media !== null && !media.play;
  const embed = local ? null : (media?.embed ?? null);
  const youtube = useYouTubeEmbed(embed);
  // 嵌着的播放器开着（还在等 YouTube、能放了）；YouTube 不给放、没联网时换回封面
  const embedded = embed !== null && (youtube.phase === 'loading' || youtube.phase === 'ready');
  const video = useRef<HTMLVideoElement>(null);
  // 文字稿跟着放到哪亮：嵌着放 YouTube 照中转页报的时间，本机放的照播放器
  const playing = useMemo(() => videoClock(() => video.current), []);
  const clock = embedded ? youtube.clock : playing;
  // 本机文件读出画面比例以后按它排
  const [own, setOwn] = useState<number | null>(null);
  const size = media?.ratio ?? (local ? null : facts?.cover);
  const ratio = own ?? (size ? size.width / size.height : source?.tall ? 9 / 16 : 16 / 9);
  const now = new Date();
  const day = dateText(item.savedAt, now);
  const title = text?.title ?? facts?.title ?? item.lead;
  const summary = text?.summary ?? media?.summary;
  const run = useEpisodes(shell, item.id, media, picked);
  const episode = run.parts.find((one) => one.page === media?.page) ?? null;
  // 多集的写眼前这一集多长，一共多长写在选集那一行
  const duration = episode ? (episode.seconds === null ? null : clockText(episode.seconds)) : (facts?.duration ?? null);
  // 在浏览器里打开原视频：多集的开这一集
  const page = media?.link ?? item.url;
  const canJump = Boolean(media?.play) || !local;
  const file = media?.file && episode ? { ...media.file, state: episode.state } : (media?.file ?? null);
  const saved = useVideoFile(shell, item, local ? null : file, episode && { page: episode.page, total: run.parts.length });
  const online = useOnlinePlayer(saved?.state === 'gone' ? null : (media?.player ?? null));
  // 改看在线的：下完了也不自己换过去，等人点「播放本机视频」
  const watch = (at = 0) => (run.wait(null), online.open(at));
  // 哪个文件正在放（选集那一行的编号换成跳动的短条）
  const [sounding, setSounding] = useState<string | null>(null);
  const on = Boolean(media?.play) && sounding !== null && sounding === media?.file?.name;
  const choose = (part: VideoPart) => {
    const v = part.page === media?.page ? video.current : null;
    if (v) return void (v.paused ? v.play().catch(() => {}) : v.pause());
    online.close();
    run.choose(part);
  };
  // 电脑上拖进来的没有下载、删除可言：播放器的「⋯」和右键只给导出原件
  const dragged = (withIcon: boolean): MenuEntry[] =>
    local ? [{ label: '导出视频', ...(withIcon ? { icon: 'export' as const } : {}), onSelect: () => exportItems([item], 'media') }] : [];
  const restore = useVideoRestore(item.id, media?.play ?? null, media?.file ?? null, media?.backup ?? null);
  // 原视频没有了、本机也没有、又没有文字稿的：点「转写」也转不了，那一块不摆
  const mute = saved?.state === 'gone' && !media?.play && media?.transcript?.state !== 'done';
  const act = useTranscribeActions(shell, item.id, Boolean(media?.file), onSettings);
  const seek = (second: number) => {
    const v = video.current;
    if (!v) {
      if (youtube.seek(second) || local) return;
      return media?.player ? watch(second) : shell.openLink(timedUrl(page, item.source, second));
    }
    v.currentTime = second;
    void v.play().catch(() => {});
  };
  return (
    // data-state：资料库记着的平台视频下没下，检查照它看
    <article className="video-detail" data-phase={state.phase} data-state={saved?.state}>
      <PinnedStage ratio={ratio} live={Boolean(media?.play) || embedded || online.phase === 'ready'}>
        {online.src ? (
          <OnlineFrame src={shell.playerAddress(online.src)} online={online} cover={facts?.cover?.src ?? null} title={title} />
        ) : media?.play && restore.label ? (
          <div className="vd-lost">
            <Picture src={null} lostLabel={restore.label} action={restore.action} />
          </div>
        ) : media?.play ? (
          <VideoPlayer
            key={media.file?.name}
            src={media.play}
            autoPlay={run.waiting !== null && run.waiting === media.file?.name}
            video={video}
            poster={<Picture src={facts?.cover?.src ?? null} edge={false} />}
            menu={local ? () => dragged(false) : saved?.menu}
            onContextMenu={(event) => {
              addContextEntries(event, [...restore.entries(), ...dragged(true)]);
              saved?.onContextMenu(event);
            }}
            events={{
              onLoadedMetadata: ({ currentTarget: v }) => {
                if (v.videoWidth && v.videoHeight) setOwn(v.videoWidth / v.videoHeight);
              },
              onError: restore.onError,
              onPlay: () => (run.wait(null), setSounding(media.file?.name ?? null)),
              onPause: () => setSounding(null),
            }}
          />
        ) : embedded && embed ? (
          <YouTubeFrame embed={embed} youtube={youtube} cover={facts?.cover?.src ?? null} title={title} />
        ) : unsupported ? (
          <div className="vd-lost" data-format="">
            <Picture
              src={null}
              edge={false}
              lostLabel={restore.action ? localLostLabel(media?.backup?.damaged) : CANNOT_DECODE}
              action={
                restore.action ?? (
                  <Button size="sm" onClick={() => void openFile(shell, item.id)}>
                    用默认程序打开
                  </Button>
                )
              }
            />
          </div>
        ) : local ? (
          <button
            type="button"
            className="vd-poster part-focus"
            onClick={() => cannotPlay(state.phase)}
            data-tip="播放"
          >
            <Picture src={facts?.cover?.src ?? null} edge={false} />
            <span className="vd-play">
              <Icon name="play" size="xl" />
            </span>
            <span className="vd-cap vd-src">本机文件</span>
            {duration && <span className="vd-cap vd-dur">{duration}</span>}
          </button>
        ) : saved?.state === 'gone' ? (
          // 原视频没有了：只剩封面，不画播放钮、不写在线播放，点了也是打不开的页面
          <div className="vd-poster" data-gone="" onContextMenu={saved.onContextMenu}>
            <Picture src={facts?.cover?.src ?? null} edge={false} />
            {duration && <span className="vd-cap vd-dur">{duration}</span>}
          </div>
        ) : (
          <button
            type="button"
            className="vd-poster part-focus"
            data-phase={embed ? youtube.phase : undefined}
            onClick={() => (media?.player ? watch() : embed && youtube.phase === 'offline' ? youtube.retry() : shell.openLink(page))}
            onContextMenu={saved?.onContextMenu}
            data-tip={(embed ? youtube.phase : online.phase) === 'offline' ? '再试一次' : media?.player ? '在线播放（360P）' : '在浏览器打开原视频播放'}
          >
            <Picture src={facts?.cover?.src ?? null} edge={false} />
            <span className="vd-play">
              <Icon name="play" size="xl" />
            </span>
            <span className="vd-cap vd-src">
              {episode && `第 ${episode.page} 集 · `}
              {saved?.state === 'pending'
                ? pendingCaption(media?.progress ?? null, run.waiting === media?.file?.name)
                : posterCaption(embed ? youtube.phase : online.phase, episode ? '' : (source?.name ?? ''))}
            </span>
            {duration && <span className="vd-cap vd-dur">{duration}</span>}
          </button>
        )}
      </PinnedStage>
      <h1 className="vd-title" data-content="">
        {title}
      </h1>
      {local ? (
        <div className="vd-meta">
          <span className="vd-file-ic" aria-hidden="true">
            <Icon name="video" size="sm" />
          </span>
          <Facts parts={[facts?.file?.ext, facts?.file?.size, duration && `时长 ${duration}`, `添加于 ${day}`]} />
        </div>
      ) : (
        <div className="vd-meta" data-author-head="">
          <button type="button" className="vd-av part-focus" disabled={!onAuthor} onClick={onAuthor} aria-label={`前往 ${item.authorName} 的作者页`}>
            <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="xs" data-content="" />
          </button>
          <button type="button" className="vd-name part-focus" disabled={!onAuthor} onClick={onAuthor} data-content="">
            {item.authorName}
          </button>
          <Facts lead parts={[source?.name, `收藏于 ${day}`, !episode && duration && `时长 ${duration}`]} />
        </div>
      )}
      {saved && media && !media.play && <MissingVideo state={saved.state} reason={media.file?.error ?? null} onRetry={saved.download} />}
      {saved && media && online.src && (
        <OnlineNote
          state={media.play ? 'done' : saved.state}
          progress={media.progress}
          onDownload={saved.download}
          onPlayLocal={() => (run.wait(media.file?.name ?? null), online.close())}
        />
      )}
      {run.parts.length > 0 && <Episodes parts={run.parts} page={run.page} playing={on} onChoose={choose} />}
      {summary && (
        <p className="vd-sum" data-content="">
          {summary}
        </p>
      )}
      {text?.after}
      {media?.counts && <BiliCounts publishedAt={item.publishedAt} counts={media.counts} />}
      {mute ? null : media?.file ? (
        <div className="vd-trans">
          <TranscriptSection
            key={`${item.id}/${media.file.name}`}
            file={media.file.name}
            transcript={media.transcript}
            act={act}
            onSettings={onSettings}
            onSeek={seek}
            note={uncaptionedText(media.uncaptioned, episode !== null)}
            clock={clock}
          />
        </div>
      ) : media && (
        <section className="vd-trans">
          <h2>文字稿</h2>
          {media.lines.length > 0 ? (
            media.lines.map((line, k) => (
              <button
                key={k}
                type="button"
                className="vd-line part-focus"
                disabled={!canJump}
                onClick={() => seek(seconds(line.at))}
                data-tip={canJump ? '跳转到视频的此位置' : undefined}
              >
                <span className="vd-t">{line.at}</span>
                <span className="vd-x" data-content="">
                  {line.text}
                </span>
              </button>
            ))
          ) : (
            <div className="vd-callout">
              <div className="vd-callout-t">尚无文字稿</div>
              <div className="vd-callout-s">{local ? '本地语音识别未就绪，暂时无法搜索此视频中的语音。' : '本地语音识别未就绪，此内容仅保存了标题和简介。'}</div>
            </div>
          )}
        </section>
      )}
      {state.phase === 'failed' && <p className="vd-failed">无法读取简介和文字稿：{state.message}</p>}
    </article>
  );
}

/** 信息行里的几段：每段不拆开，放不下时只在「·」处折行（lead：前面已经有作者名，第一段前面也要一个「·」） */
/** 封面左下那颗胶囊：嵌着放的 YouTube 不给放、没联网时说清楚，别的写哪个平台、在线播放（多集的前面写着第几集，不再写平台） */
function posterCaption(phase: YouTubePhase | null, platform: string) {
  if (phase === 'blocked') return '去 YouTube 看';
  if (phase === 'offline') return '联网后才能放';
  return platform ? `${platform} · 在线播放` : '在线播放';
}

/** 在下的：下到几成；等着它下完接着放的说一声 */
function pendingCaption(progress: number | null, waiting: boolean) {
  return `正在下载${progress === null ? '' : ` ${progress}%`}${waiting ? ' · 完成后播放' : ''}`;
}

const CANNOT_DECODE = '系统不支持播放此格式';

/** 本机的视频播不了：后台没开，或者文件不在了（格式放不了的另有一块） */
function cannotPlay(phase: string) {
  if (phase === 'loading') return;
  showToast(phase === 'offline' ? '无法连接后台，暂时无法播放' : '未找到此视频文件，可能已被移走或删除', { icon: 'alert' });
}

function Facts({ parts, lead = false }: { parts: readonly (string | null | undefined | false)[]; lead?: boolean }) {
  return (
    <>
      {parts
        .filter((one): one is string => Boolean(one))
        .map((one, k) => (
          <Fragment key={one}>
            {(lead || k > 0) && (
              <span className="vd-dot" aria-hidden="true">
                ·
              </span>
            )}
            <span className="vd-fact">{one}</span>
          </Fragment>
        ))}
    </>
  );
}

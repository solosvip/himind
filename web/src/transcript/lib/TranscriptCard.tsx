// 一个视频转好的文字，点了胶囊在「视频文字」那一行下面展开的卡片（视频转文字待定第 29 张）：浅灰底、圆角。
// 顶上左边「校对稿｜时间线」两页，默认整理稿；没整理过的只有时间线、不出两页（原来叫「原文」，改叫「时间线」免得和翻译的「显示原文」撞名）。
// 右边「收起」（收回成胶囊）；开着「自动校对」、还没整理过的右边多一颗「校对」（以前转好的补一份，第 05 张）。
// 外文的（后台判的 foreign）右边多一颗「翻译」：用「外文翻译」那个模型两页都翻，翻好了换成「译」小标加「显示原文」，切回原文是「显示译文」
// （和推文的翻译一样）；没翻成写「重试翻译」，原因在提示条里。重新整理过的整理稿还没翻，又出「翻译」，翻好前两页都照原文画。
// 开着「外文的转完翻成中文」时后台自己翻：排着、在翻时「翻译」在做；没翻成写「重试翻译」，原因鼠标停上去看（translating）。
// 翻好一段换一段（和正文一样）：按钮写「正在翻译 35%」、旁边细进度条，没翻到的段先是原文；停在半路的写「继续翻译」。
// 展开就是整份，不再先露一截；太长时卡片底下也有一个「收起」。卡片底下一行小字写谁转的、谁整理的（后台记下的，以前转好的没记就不写）。
// 时间线里的时间能点：视频离这里远，点了页面滚回那个视频、从那一秒开始放（onSeek）。
// 视频详情里当正文（heading，抖音这条线第 07 张）：头一行左边是「文字稿」，没有底色，也没有「收起」（整份一直开着）；
// 在白纸上，「校对稿｜时间线」用白块里那种分段切换。
// 整理稿那一页：排着整理、在整理写一行；没整理成写「校对失败」、原因鼠标停上去看，带「重试」；时间线照样能看。
// 跟着放到哪亮（2026-12-17 用户在问答台定「浅蓝底」「跟着滚，你一动就停」）：给了 clock 的，时间线里正在说的那一句垫浅蓝底、时间变蓝；
// 整理稿没有时间，不亮。给了 follow 的（视频停在顶上的详情）那一句快走出去时跟着滚，自己滚过出「回到正在说的」（useFollowNow）。
import { useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { stamp, translatedPercent, type Transcript } from '../../bridge';
import { Button, Progress, Segmented, StatusDot, type SegmentedOption } from '../../parts';
import { SteadyReading, useTranslateWatch } from '../../translate-flow';
import { TranslatedMark } from '../../tweet';
import { BackToNow } from './BackToNow';
import { modelsLine, tidyLook } from './look';
import { nowSegment, type PlayClock } from './playClock';
import { useFollowNow } from './useFollowNow';

type Page = 'tidied' | 'timeline';

const PAGES: readonly SegmentedOption<Page>[] = [
  { value: 'tidied', label: '校对稿' },
  { value: 'timeline', label: '时间线' },
];

/** 一页超过这么多段（整理稿的段、时间线的行），卡片底下也放一个「收起」 */
export const LONG = 8;

export interface TranscriptCardProps {
  transcript: Transcript;
  /** 「文字稿」或者「视频 2 的文字稿」（读屏软件念） */
  title: string;
  /** 开着「自动校对」：还没整理过的右边有「校对」 */
  tidyOn: boolean;
  /** 点了「校对」「重试」、后台还没回话 */
  busy: boolean;
  onTidy(): void;
  /** 点了「翻译」、后台还没回话 */
  translating: boolean;
  /** 上回点「翻译」没成：按钮写「重试翻译」 */
  translateFailed: boolean;
  onTranslate(): void;
  /** 点时间线里的时间：从第几秒放 */
  onSeek(second: number): void;
  /** 收回成胶囊；当正文时没有 */
  onClose?(): void;
  /** 当正文时头一行左边的标题（「文字稿」）：没有底色、没有「收起」 */
  heading?: string;
  /** 视频放到哪：给了的时间线里正在说的那一句亮 */
  clock?: PlayClock;
  /** 跟着滚（视频停在顶上的详情）：那一句快走出看得见的地方时滚过去 */
  follow?: boolean;
}

/** 没给 clock 时 useSyncExternalStore 要的那一份：什么都不听 */
const deaf = () => () => {};

export function TranscriptCard(props: TranscriptCardProps) {
  const { transcript, title, tidyOn, busy, onTidy, translating, translateFailed, onTranslate, onSeek, onClose, heading, clock, follow = false } = props;
  const { segments, tidied, tidying, translation } = transcript;
  // 翻全了：时间线翻过，有整理稿的整理稿也翻过（重新整理以后整理稿的译文作废，要补翻）
  const whole = translation !== null && (!tidied || translation.tidied !== null);
  const auto = transcript.translating;
  const autoFailed = auto?.state === 'failed' ? auto : null;
  const [original, setOriginal] = useState(false);
  const working = translating || (!!auto && !autoFailed) || transcript.draftProgress?.running === true;
  const percent = translatedPercent(transcript.draftProgress);
  const showing = whole ? (original ? null : translation) : (transcript.draft ?? null);
  const acts = useRef<HTMLDivElement>(null);
  useTranslateWatch(acts, working ? percent : null);
  const paragraphs = split(showing?.tidied ?? tidied);
  const paged = paragraphs.length > 0 || tidying !== null;
  const [picked, setPicked] = useState<Page>('tidied');
  const page: Page = paged ? picked : 'timeline';
  const canTidy = tidyOn && !tidied && !tidying && segments.length > 0;
  const count = page === 'tidied' ? paragraphs.length : segments.length;
  const models = modelsLine(transcript.models);
  const starts = useMemo(() => segments.map((one) => one.start), [segments]);
  // 只在换了一句时重画（视频每秒报好几回时间）
  const playing = useSyncExternalStore(clock?.subscribe ?? deaf, () => (clock ? nowSegment(starts, clock.read()) : null));
  const now = page === 'timeline' ? playing : null;
  const timeline = useRef<HTMLDivElement>(null);
  const follows = useFollowNow(timeline, now, follow && page === 'timeline');
  return (
    <section
      className={heading ? 'vt-body' : 'vt-card'}
      aria-label={title}
      data-page={page}
      data-showing={showing ? (whole ? 'translation' : 'draft') : 'original'}
      data-transcript={heading ? 'done' : undefined}
    >
      <div className="vt-card-head">
        {heading && <h2 className="vt-heading">{heading}</h2>}
        {/* 当正文时在白纸上，用白块里那种（灰底、选中格是白的） */}
        {paged && <Segmented options={PAGES} value={picked} onChange={setPicked} label="校对稿和时间线" surface={heading ? 'block' : 'glass'} />}
        <div ref={acts} className="vt-card-acts" data-percent={percent ?? undefined}>
          <SteadyReading at={`${transcript.draftProgress?.done ?? (whole ? 'whole' : 'none')}`} />
          {canTidy && (
            <Button size="sm" variant="plain" busy={busy} onClick={onTidy}>
              校对
            </Button>
          )}
          {transcript.foreign && !whole && (
            <>
              {!working && percent !== null && <span className="vt-note translate-percent">已翻译 {percent}%</span>}
              {working && percent !== null && <Progress value={percent} moving label="翻译进度" />}
              <Button size="sm" variant="plain" busy={working} onClick={onTranslate} title={autoFailed?.error ?? undefined}>
                {working && percent !== null ? `正在翻译 ${percent}%` : transcript.draft ? '继续翻译' : translateFailed || autoFailed ? '重试翻译' : '翻译'}
              </Button>
            </>
          )}
          {whole && (
            <>
              {showing && <TranslatedMark />}
              <Button size="sm" variant="plain" onClick={() => setOriginal(!original)}>
                {showing ? '显示原文' : '显示译文'}
              </Button>
            </>
          )}
          {onClose && (
            <Button size="sm" variant="plain" onClick={onClose}>
              收起
            </Button>
          )}
        </div>
      </div>
      {page === 'tidied' ? (
        <>
          {tidying && <TidyLine tidying={tidying} busy={busy} onTidy={onTidy} />}
          {paragraphs.length > 0 && (
            <div className="vt-text" data-text="tidied">
              {paragraphs.map((one, k) => (
                <p key={k} className="vt-para" data-content="">
                  {one}
                </p>
              ))}
            </div>
          )}
        </>
      ) : segments.length === 0 ? (
        <p className="vt-note">未识别出说话内容</p>
      ) : (
        <div ref={timeline} className="vt-text" data-text="timeline">
          {segments.map((one, k) => (
            <p key={k} className="vt-seg" data-now={k === now || undefined}>
              <button
                type="button"
                className="vt-at part-focus"
                aria-label={`从 ${stamp(one.start)} 开始播放`}
                onClick={() => {
                  follows.resume();
                  onSeek(one.start);
                }}
              >
                {stamp(one.start)}
              </button>
              <span data-content="">{showing?.segments[k] || one.text}</span>
            </p>
          ))}
        </div>
      )}
      {(models || (onClose && count > LONG)) && (
        <div className="vt-card-foot">
          {models && <p className="vt-models">{models}</p>}
          {onClose && count > LONG && (
            <Button size="sm" variant="plain" onClick={onClose}>
              收起
            </Button>
          )}
        </div>
      )}
      {follows.away && <BackToNow toward={follows.away} onBack={follows.back} />}
    </section>
  );
}

function TidyLine({ tidying, busy, onTidy }: { tidying: NonNullable<Transcript['tidying']>; busy: boolean; onTidy(): void }) {
  const look = tidyLook(tidying);
  return (
    <div className="vt-line" role="status" data-tidying={tidying.state}>
      <StatusDot state={look.dot} />
      <span className="vt-note" title={look.why ?? undefined}>
        {look.label}
      </span>
      {tidying.state === 'failed' && (
        <Button size="sm" variant="plain" busy={busy} onClick={onTidy}>
          重试
        </Button>
      )}
    </div>
  );
}

/** 整理稿照空行分段 */
const split = (text: string | null) => (text ? text.split(/\n\s*\n/).map((one) => one.trim()).filter(Boolean) : []);

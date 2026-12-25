// 视频详情里的「文字稿」（抖音这条线第 07 张；视频转文字规格：视频来源转好的文字就是正文，2026-12-16 用户定小红书视频笔记也照抖音）：
// 转好了，标题「文字稿」下面直接是整份（TranscriptCard 当正文的样子：校对稿｜时间线两页、校对、翻译，没有底色、没有收起）；
// 还没转、排着、在转、没转成时标题下面一颗胶囊，和推文详情「视频文字」那一行的一样（说法在 look.ts）：点「转写」「重试」叫后台转。
// 服务没设好、还没转过的不出胶囊，写差什么、带「打开设置」。转不转、点了还没回话由用它的地方交进来（useTranscribeActions）。
// 文字稿来自平台字幕的（YouTube，YouTube这条线第 05 张；哔哩哔哩，哔哩哔哩这条线第 08 张）有字幕就是字幕；没有字幕的照样出「转写」
// （没下到本机的先下工具，临时下声音来转）。为什么没有字幕、怎么补上写在下面一行（note），转起来就收掉。
// 网站说没有声音的（silent，Instagram这条线第 07 张）只写一句，不出胶囊。
import type { Transcript } from '../../bridge';
import { Button, StatusDot } from '../../parts';
import { capLook, silentText } from './look';
import type { PlayClock } from './playClock';
import { TranscriptCard } from './TranscriptCard';
import type { TranscribeActions } from './useTranscribeActions';
import './transcript.css';

export interface TranscriptSectionProps {
  /** 视频/ 里的文件名 */
  file: string;
  /** 转到哪了；没转过是 null */
  transcript: Transcript | null;
  act: TranscribeActions;
  onSettings?(): void;
  /** 点时间线里的时间：从第几秒放 */
  onSeek(second: number): void;
  /** 还没有文字稿时，胶囊下面多说的一句（没带来平台字幕的原因） */
  note?: string | null;
  /** 网站说这段视频没有声音 */
  silent?: boolean;
  /** 视频放到哪：时间线里正在说的那一句亮，视频停在顶上，跟着滚（TranscriptCard） */
  clock?: PlayClock;
  /** 视频在原处放、不停在顶上（Reddit 帖子，Reddit这条线第 02 张）：只亮不跟着滚，和推文的视频一样 */
  inPlace?: boolean;
}

export function TranscriptSection({ file, transcript, act, onSettings, onSeek, note, silent = false, clock, inPlace }: TranscriptSectionProps) {
  if (transcript?.state === 'done') {
    return (
      <TranscriptCard
        heading="文字稿"
        title="文字稿"
        transcript={transcript}
        tidyOn={act.tidyOn}
        busy={act.busy.has(file)}
        onTidy={() => act.tidy(file)}
        translating={act.translating.has(file)}
        translateFailed={act.translateFailed.has(file)}
        onTranslate={() => act.translate(file)}
        onSeek={onSeek}
        clock={clock}
        follow={!inPlace}
      />
    );
  }
  const look = capLook(transcript, null);
  const doing = act.busy.has(file);
  const mute = silent && !transcript;
  const missing = act.unset !== null && !transcript;
  return (
    <section className="vt-body" aria-label="文字稿" data-transcript={mute ? 'silent' : missing ? 'unset' : look.phase}>
      <div className="vt-card-head">
        <h2 className="vt-heading">文字稿</h2>
      </div>
      <div className="vt">
        {mute ? (
          <span className="vt-note">{silentText(null)}</span>
        ) : missing ? (
          <>
            <span className="vt-note">{act.unset}</span>
            {onSettings && (
              <Button size="sm" variant="plain" onClick={onSettings}>
                打开设置
              </Button>
            )}
          </>
        ) : (
          <Button
            size="sm"
            className="vt-cap"
            data-transcript={look.phase}
            data-file={file}
            title={look.why ?? undefined}
            aria-disabled={look.act === null || undefined}
            busy={doing}
            onClick={() => look.act && act.start(file)}
          >
            {look.dot && !doing && (
              <span className="vt-dot">
                <StatusDot state={look.dot} />
              </span>
            )}
            {look.label}
          </Button>
        )}
      </div>
      {note && !doing && (!transcript || transcript.state === 'failed') && <p className="vt-note vt-why">{note}</p>}
    </section>
  );
}

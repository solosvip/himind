// 推文详情属性表里「视频文字」那一行（视频转文字待定第 29 张；2026-11-27 用户定放在「分类」「给 AI」这几行里，不放在视频下面）：
// 一个视频一颗胶囊，和「复制路径」一个样子，状态都写在胶囊里（各说什么在 look.ts）。点转好的那颗，这一行下面展开它的卡片（TranscriptCard），
// 同时只开一张，点另一颗换成那个视频的；收起时焦点回到那颗胶囊。
// 服务没设好（unset）时还没转过的不出胶囊，写差什么、带「去设置」；转过的照旧能看。
// 网站说没有声音的（silent，Instagram这条线第 07 张）那一颗的位置写一句「视频 2 没有声音」。
// 只管画：转不转、去不去设置、点了还没回话（busy）、翻没翻、从第几秒放由用它的地方（推文详情）交进来。
// 从搜索结果点开、文字稿里有搜到的词（openFor，待定第 44 张）：那张卡片第一回转好时自己展开一次，自己点过胶囊以后不再自己开。
import { useEffect, useRef, useState } from 'react';
import type { Transcript } from '../../bridge';
import { Icon } from '../../icons';
import { Button, StatusDot } from '../../parts';
import { capLook, silentText } from './look';
import type { PlayClock } from './playClock';
import { TranscriptCard } from './TranscriptCard';
import './transcript.css';

/** 一个能转文字的视频 */
export interface VideoText {
  /** 视频/ 里的文件名 */
  file: string;
  /** 这一条里不止一个视频时是第几个（后台数的，和 内容.md 一样）；只有一个是 null */
  number: number | null;
  /** 转到哪了；没转过是 null */
  transcript: Transcript | null;
  /** 网站说这段视频没有声音 */
  silent?: boolean;
}

export interface VideoTextsProps {
  videos: readonly VideoText[];
  /** 服务没设好时差什么；设好了、还不知道（null）照设好了画，不闪一下 */
  unset: string | null;
  /** 点了、后台还没回话的视频（文件名） */
  busy: ReadonlySet<string>;
  /** 开着「自动校对」（第 05 张）：转好了、还没整理过的卡片里有「校对」 */
  tidyOn: boolean;
  /** 点「转写」「重试」 */
  onStart(file: string): void;
  /** 点「校对」、整理失败的「重试」 */
  onTidy(file: string): void;
  /** 点了「翻译」、后台还没回话的视频（待定第 29 张）；上回没翻成的视频（按钮写「重试翻译」） */
  translating: ReadonlySet<string>;
  translateFailed: ReadonlySet<string>;
  onTranslate(file: string): void;
  onSettings?(): void;
  /** 点时间线里的时间：滚回那个视频、从第几秒放 */
  onSeek(file: string, second: number): void;
  /** 从搜索结果点开时，文字稿里有搜到的词的那个视频（文件名）：自己展开它；没有是 null */
  openFor?: string | null;
  /** 那个视频放到哪：卡片的时间线里正在说的那一句亮（视频不停在顶上，不跟着滚） */
  clockOf?(file: string): PlayClock;
}

export function VideoTexts(props: VideoTextsProps) {
  const { videos, unset, busy, tidyOn, onStart, onTidy, translating, translateFailed, onTranslate, onSettings, onSeek, openFor = null, clockOf } = props;
  const [open, setOpen] = useState<string | null>(null);
  /** 自己点过胶囊了：搜到的那张不再自己开 */
  const touched = useRef(false);
  useEffect(() => {
    if (openFor && !touched.current) setOpen(openFor);
  }, [openFor]);
  const caps = useRef(new Map<string, HTMLButtonElement>());
  const nameOf = (one: VideoText, n: number) => (videos.length > 1 ? `视频 ${one.number ?? n + 1}` : null);
  const shown = videos.findIndex((one) => one.file === open && one.transcript?.state === 'done');
  const current = shown >= 0 ? { ...videos[shown]!, name: nameOf(videos[shown]!, shown) } : null;
  const close = () => {
    if (open) caps.current.get(open)?.focus();
    setOpen(null);
  };
  const mute = (one: VideoText) => one.silent === true && !one.transcript;
  const missing = unset !== null && videos.some((one) => !one.transcript && !mute(one));
  return (
    <div className="vt" data-open={current ? '' : undefined}>
      {videos.map((one, n) => {
        if (mute(one)) return <span key={one.file} className="vt-note" data-file={one.file}>{silentText(nameOf(one, n))}</span>;
        if (missing && !one.transcript) return null;
        const look = capLook(one.transcript, nameOf(one, n));
        const doing = busy.has(one.file);
        const expanded = look.act === 'open' ? open === one.file : undefined;
        const click = () => {
          touched.current = true;
          if (look.act === 'open') setOpen(expanded ? null : one.file);
          else if (look.act) onStart(one.file);
        };
        return (
          <Button
            key={one.file}
            ref={(button) => {
              if (button) caps.current.set(one.file, button);
              else caps.current.delete(one.file);
            }}
            size="sm"
            className="vt-cap"
            data-transcript={look.phase}
            data-file={one.file}
            title={look.why ?? undefined}
            aria-expanded={expanded}
            aria-disabled={look.act === null || undefined}
            busy={doing}
            onClick={click}
          >
            {look.dot && !doing && (
              <span className="vt-dot">
                <StatusDot state={look.dot} />
              </span>
            )}
            {look.label}
            {look.act === 'open' && <Icon name={expanded ? 'up' : 'chevronD'} size="sm" />}
          </Button>
        );
      })}
      {missing && (
        <>
          <span className="vt-note">{unset}</span>
          {onSettings && (
            <Button size="sm" variant="plain" onClick={onSettings}>
              打开设置
            </Button>
          )}
        </>
      )}
      {current?.transcript && (
        <TranscriptCard
          key={current.file}
          transcript={current.transcript}
          title={current.name === null ? '文字稿' : `${current.name} 的文字稿`}
          tidyOn={tidyOn}
          busy={busy.has(current.file)}
          onTidy={() => onTidy(current.file)}
          translating={translating.has(current.file)}
          translateFailed={translateFailed.has(current.file)}
          onTranslate={() => onTranslate(current.file)}
          onSeek={(second) => onSeek(current.file, second)}
          onClose={close}
          clock={clockOf?.(current.file)}
        />
      )}
    </div>
  );
}

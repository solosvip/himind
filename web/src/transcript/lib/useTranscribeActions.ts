// 详情里视频转文字的那几个动作和它们的状态（视频转文字第 01、05 张，待定第 29 张；抖音这条线第 07 张起推文详情、视频详情共用）：
// 打开一条带视频的详情时问一回服务设好没有（没设好写差什么、带「去设置」）；设置里存上了跟着变（去设置的这一路上详情一直开着，不重新问；shell.transcribe.onSaved）。
// 点「转写」「重试」叫后台排进去，转到哪了跟着详情变（后台每转完一段说这一条变了，详情重要一遍）；点了、后台还没回话时那个视频在做（再点不算）。
// 没设好（unset）提示条带「去设置」；声音要临时下、工具还没下过的（tools，YouTube这条线第 08 张、哔哩哔哩这条线第 08 张）问一句，答应了带上再点一回；
// 别的没开始转的提示条说为什么。
// 整理（第 05 张）：点「校对」、整理失败的「重试」叫后台排上整理；没给「校对」分模型（unset）提示条带「去设置」。
// 翻译（待定第 29 张）：点「翻译」等后台问完模型（按钮在做）；没给「外文翻译」分模型提示条带「去设置」，别的没翻成提示条说原因、按钮写「重试翻译」。
import { useEffect, useState } from 'react';
import { TRANSCRIBE_UNSET, type Shell, type TranscribeSettings } from '../../bridge';
import { showToast } from '../../parts';
import { memoryQueuedText } from '../../shared';
import { showTranslateRefused } from '../../translate-flow';
import { askSpeechTools } from './askSpeechTools';
import { showTranscribeRefused } from './refused';

export interface TranscribeActions {
  /** 服务没设好时差什么：设好了、问回来之前是 null（照设好了画，不闪一下）；点了才知道没设好的照后台说的改上 */
  unset: string | null;
  /** 开着「自动校对」没有（问回来之前当没开，不多一颗「校对」） */
  tidyOn: boolean;
  /** 点了、后台还没回话的视频（视频/ 里的文件名）；点了「翻译」还没回话的、上回没翻成的 */
  busy: ReadonlySet<string>;
  translating: ReadonlySet<string>;
  translateFailed: ReadonlySet<string>;
  start(file: string): void;
  tidy(file: string): void;
  translate(file: string): void;
}

/** 设置里回的差什么：设好了是 null；老后台没写差什么时说「先在设置里选用什么转」 */
const unsetOf = (settings: TranscribeSettings): string | null => (settings.ready ? null : (settings.missing ?? TRANSCRIBE_UNSET));

/** withVideo：这一条有能转的视频才问设置 */
export function useTranscribeActions(shell: Shell, item: number, withVideo: boolean, onSettings?: () => void): TranscribeActions {
  const [unset, setUnset] = useState<string | null>(null);
  const [tidyOn, setTidyOn] = useState(false);
  const [busy, setBusy] = useState<ReadonlySet<string>>(new Set());
  const [translating, setTranslating] = useState<ReadonlySet<string>>(new Set());
  const [translateFailed, setTranslateFailed] = useState<ReadonlySet<string>>(new Set());
  // 换了一条：上一条没翻成的不跟过来（两条的视频常常都叫 2.mp4）
  const [failedOf, setFailedOf] = useState(item);
  if (failedOf !== item) {
    setFailedOf(item);
    setTranslateFailed(new Set());
  }
  useEffect(() => {
    if (!withVideo) return;
    let live = true;
    void shell.transcribe.settings().then((result) => {
      if (!live || !result.ok) return;
      setUnset(unsetOf(result.value));
      setTidyOn(result.value.tidy);
    });
    return () => {
      live = false;
    };
  }, [shell, item, withVideo]);
  useEffect(
    () =>
      shell.transcribe.onSaved((saved) => {
        setUnset(unsetOf(saved));
        setTidyOn(saved.tidy);
      }),
    [shell],
  );

  const flip = (set: typeof setBusy) => (file: string, on: boolean) =>
    set((before) => {
      const next = new Set(before);
      if (on) next.add(file);
      else next.delete(file);
      return next;
    });
  const mark = flip(setBusy);
  async function start(file: string, tools?: boolean) {
    mark(file, true);
    const result = await shell.transcribe.start(item, file, tools);
    mark(file, false);
    if (result.ok) {
      // 本机模型因为内存不够、要等另一个本地模型做完（本地模型统一管理第 03 张）：提示条照实说
      if (result.value.waitingFor) showToast(memoryQueuedText(result.value.waitingFor, '转写'), { icon: 'info' });
      return setUnset(null);
    }
    if (result.reason === 'tools') {
      if (await askSpeechTools(result.message)) await start(file, true);
      return;
    }
    if (result.reason === 'unset') setUnset(result.message);
    showTranscribeRefused(result, onSettings);
  }
  async function tidy(file: string) {
    mark(file, true);
    const result = await shell.transcribe.tidy(item, file);
    mark(file, false);
    if (!result.ok) showTranscribeRefused(result, onSettings);
  }
  async function translate(file: string) {
    flip(setTranslating)(file, true);
    const result = await shell.transcribe.translate(item, file);
    flip(setTranslating)(file, false);
    flip(setTranslateFailed)(file, !result.ok);
    if (!result.ok) showTranslateRefused(result, onSettings);
  }
  return {
    unset,
    tidyOn,
    busy,
    translating,
    translateFailed,
    start: (file) => void start(file),
    tidy: (file) => void tidy(file),
    translate: (file) => void translate(file),
  };
}

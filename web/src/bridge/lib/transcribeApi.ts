// 视频转文字那几条怎么发（后台的 TranscribeAPI，视频转文字第 01 张，transcribeProtocol.ts）。shell.ts 把它要的几样（要一回、改一回）交过来。
import type { Transcript, TranscribeDraft, TranscribeQueued, TranscribeSettings, TranscribeTested, TranscribeTrial } from './transcribeProtocol';
import {
  parseTranscribeQueued,
  parseTranscribeSettings,
  parseTranscribeTested,
  parseTranscript,
  TRANSCRIBE_MANY_PATH,
  TRANSCRIBE_SETTINGS_PATH,
  TRANSCRIBE_START_PATH,
  TRANSCRIBE_TEST_PATH,
  TRANSCRIBE_TIDY_PATH,
  TRANSCRIBE_UNSET,
  TRANSCRIBE_UNSET_STATUS,
  transcribeDraftBody,
  transcribeManyBody,
  transcribeStartBody,
  transcribeTrialBody,
} from './transcribeProtocol';
import type { Result } from './shell';
import { parsePictures, parsePicturesQueued, PICTURE_READ_PATH, pictureReadBody, PICTURES_PATH, type ItemPicture } from './pictureWords';
import { BACKFILL_START_PATH } from './backfillProtocol';
import { EXPORT_START_PATH } from './exportProtocol';
import { MEDIA_DOWNLOAD_PATH } from './mediaFilesProtocol';
import { parseYouTubeTools, YOUTUBE_TOOLS_NEED_STATUS, YOUTUBE_TOOLS_PATH, youtubeToolsActionBody } from './youtubeToolsProtocol';
import type { YouTubeToolsAction, YouTubeToolsStatus } from './youtubeToolsProtocol';
import { TRANSCRIPT_TRANSLATE_PATH } from './translateProtocol';

/** 视频转文字：设置那一组（读、存、试一下）、详情里点「转写」。
 * 密钥只往后台送、从不回到网页；test 照框里填的试，还没存也能试，连不上也是 ok，原因在 TranscribeTested 里 */
export interface TranscribeApi {
  settings(): Promise<Result<TranscribeSettings>>;
  save(draft: TranscribeDraft): Promise<Result<TranscribeSettings>>;
  test(trial: TranscribeTrial): Promise<Result<TranscribeTested>>;
  /** 转这个视频（file 是 视频/ 里的文件名）：排进后台的队伍，回它现在的样子；转到哪了跟着详情变。服务没设好 reason 是 unset；
   * 声音要临时下的（没有字幕的 YouTube 视频、没下到本机的哔哩哔哩视频）、工具没下好 reason 是 tools，用户答应了带 tools 再点一回 */
  start(item: number, file: string, tools?: boolean): Promise<Result<Transcript>>;
  /** 几条一起转（列表多选「更多 → 转写」，第 04 张）：这几条里还没转好的视频都排上，回排上几个、跳过几个；服务没设好 reason 是 unset，
   * 里面有没下到本机的哔哩哔哩视频、工具没下过 reason 是 tools */
  startMany(items: readonly number[], tools?: boolean): Promise<Result<TranscribeQueued>>;
  /** 整理这个视频转好的文字（详情里点「校对」「重试」，第 05 张）：排进后台的队伍，回它现在的样子；没给「校对」分模型 reason 是 unset */
  tidy(item: number, file: string): Promise<Result<Transcript>>;
  /** 翻译这个视频的文字稿（待定第 29 张，卡片右上角点「翻译」）：用「外文翻译」那个模型，两页都翻，回翻好的样子；没选模型 reason 是 unset */
  translate(item: number, file: string): Promise<Result<Transcript>>;
  /** 这一条里能认字的图，各认到哪了；一张都没有是空的 */
  pictures(item: number): Promise<Result<ItemPicture[]>>;
  /** 认这几张图里的字（files 是 图片/ 里的文件名，认过的再认一遍）：排进后台的队伍，回排上了几张；认好一张后台说一声这一条变了 */
  readPictures(item: number, files: readonly string[]): Promise<Result<number>>;
  /** 设置存上了就告诉它（存好的样子）；回的是取消。详情去设置的这一路上一直开着、不重开，
   * 「先在设置里选用什么转」靠它跟着变（去设置存好、点「返回」回来就没了） */
  onSaved(listener: (saved: TranscribeSettings) => void): () => void;
  /** 视频下载工具下好没有（设置「视频转写」那一行，YouTube这条线第 08 张）；act 是点「下载」「检查更新」，开始了就回，进度再问 */
  tools(): Promise<Result<YouTubeToolsStatus>>;
  toolsAct(action: YouTubeToolsAction): Promise<Result<YouTubeToolsStatus>>;
}

/** 点「转写」这几条后台说不能开始的（shell.ts 照它回）：没设好用什么转、没给「校对」分模型的出「去设置」（unset），
 * 没下视频下载工具的问一句（tools；开始导出时导的里面有 YouTube 视频的也是，YouTube这条线第 09 张；
 * 下载、补下载、导出的里面有哔哩哔哩视频的也是，哔哩哔哩这条线第 06 张）；别的是 null */
const UNSET_TRANSCRIBE: ReadonlySet<string> = new Set([TRANSCRIBE_START_PATH, TRANSCRIBE_MANY_PATH, TRANSCRIBE_TIDY_PATH]);
const ASK_TOOLS: ReadonlySet<string> = new Set([TRANSCRIBE_START_PATH, TRANSCRIBE_MANY_PATH, EXPORT_START_PATH, MEDIA_DOWNLOAD_PATH, BACKFILL_START_PATH]);
export function transcribeRefused(path: string, status: number, error: string | null): Result<never> | null {
  if (status === TRANSCRIBE_UNSET_STATUS && UNSET_TRANSCRIBE.has(path)) return { ok: false, reason: 'unset', message: error ?? TRANSCRIBE_UNSET };
  if (status === YOUTUBE_TOOLS_NEED_STATUS && ASK_TOOLS.has(path)) return { ok: false, reason: 'tools', message: error ?? '要先下载视频下载工具' };
  return null;
}

export interface TranscribeWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}

export function transcribeApi({ get, send }: TranscribeWire): TranscribeApi {
  const listeners = new Set<(saved: TranscribeSettings) => void>();
  return {
    settings: () => get(TRANSCRIBE_SETTINGS_PATH, [], parseTranscribeSettings, '视频转写的设置'),
    save: async (draft) => {
      const result = await send('POST', TRANSCRIBE_SETTINGS_PATH, transcribeDraftBody(draft), parseTranscribeSettings, '视频转写的设置');
      if (result.ok) for (const listener of [...listeners]) listener(result.value);
      return result;
    },
    test: (trial) => send('POST', TRANSCRIBE_TEST_PATH, transcribeTrialBody(trial), parseTranscribeTested, '测试的结果'),
    start: (item, file, tools) => send('POST', TRANSCRIBE_START_PATH, transcribeStartBody(item, file, tools), parseTranscript, '转写'),
    startMany: (items, tools) => send('POST', TRANSCRIBE_MANY_PATH, transcribeManyBody(items, tools), parseTranscribeQueued, '转写'),
    tidy: (item, file) => send('POST', TRANSCRIBE_TIDY_PATH, transcribeStartBody(item, file), parseTranscript, '校对视频文字'),
    translate: (item, file) => send('POST', TRANSCRIPT_TRANSLATE_PATH, transcribeStartBody(item, file), parseTranscript, '视频文字的译文'),
    pictures: (item) => get(PICTURES_PATH, [`id=${item}`], parsePictures, '图片文字'),
    readPictures: (item, files) => send('POST', PICTURE_READ_PATH, pictureReadBody(item, files), parsePicturesQueued, '图片文字'),
    onSaved: (listener) => {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
    tools: () => get(YOUTUBE_TOOLS_PATH, [], parseYouTubeTools, '视频下载工具的状态'),
    toolsAct: (action) => send('POST', YOUTUBE_TOOLS_PATH, youtubeToolsActionBody(action), parseYouTubeTools, '视频下载工具的状态'),
  };
}

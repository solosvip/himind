// 视频和文件（第 1 段第 33 张工单，新原型 视频.js、文件.js）：列表里一张卡片、一行要的跟着列表来（protocol.ts 的 VideoFacts、FileFacts），
// 打开一条时再要详情（/v1/items/media）：视频的简介、本机文件能不能直接播、转文字转到哪了；PDF 的页；MD 的全文。
// 后台给的只有资料库记着的平台视频（抖音），转文字转到哪了（transcript）和推文详情里每个视频带的一样（抖音这条线第 07 张）；
// 本机的视频和文件后台还不收，只有检查里的假外框回（docs/adr/0007：没接数据的页面先藏起来），原型样例的文字稿一句一句写好在 lines 里。
// 只在备份里的视频（待定第 163 张）带着 backup，和图文详情同一份；读不懂只是没有「从备份恢复」，详情照旧画。
// 后台的空值不写字段，这里读成 null；读不懂整条算读不懂，不半截显示。
import { parseDetailBackup, type DetailBackup } from './detailBackup';
import type { NoteFileState } from './noteProtocol';
import { isCount, isFields, isInteger, parseSized } from './protocol';
import { parseTranscript, type Transcript } from './transcribeProtocol';

export const MEDIA_PATH = '/v1/items/media';

/** 原型样例文字稿的一句：从视频的哪儿开始（「01:05」）、说了什么 */
export interface TranscriptLine {
  at: string;
  text: string;
}

/** 资料库记着的平台视频（抖音这条线第 03 张）：视频/ 里叫什么、下没下（详情的「⋯」、右键菜单照它写单独下载、删除已下载的、导出）；
 *  error 是没下成的原因（哔哩哔哩这条线第 06 张：没下到本机就放不了，详情里写出来），没有是 null */
export interface MediaFile {
  name: string;
  state: NoteFileState;
  error: string | null;
}

/** 没有文字稿的哔哩哔哩视频，存的时候为什么没带来字幕（哔哩哔哩这条线第 08 张）：网页没登录、没读到、在封面上存的 */
export type Uncaptioned = 'login' | 'unread' | 'unopened';

export type MediaDetail =
  /** play：能直接播的地址：本机文件、下好的平台视频是 himind://files/…，没下的平台视频是原网站的（抖音），原网站放不了的是 null（用浏览器打开原视频）；
   *  embed：嵌着放的地址（YouTube：后台给的本机中转页，里面是 YouTube 官方的播放器，YouTube这条线第 05 张），没有是 null；
   *  ratio：画面的宽高，不知道时 null；file：资料库记着的平台视频，本机的文件、没记的是 null；
   *  transcript：资料库记着的视频转文字转到哪了，没转过是 null；uncaptioned：没带来字幕的原因，带来了、真没有的是 null；
   *  link：这一集自己的网页地址（多集的哔哩哔哩视频），和这条收藏的地址一样的是 null；lines：原型样例写好的文字稿（后台不给）；
   *  backup：只在备份里的视频、封面，没有是 null */
  | {
      kind: 'video';
      id: number;
      summary: string;
      transcript: Transcript | null;
      uncaptioned: Uncaptioned | null;
      link: string | null;
      lines: TranscriptLine[];
      play: string | null;
      embed: string | null;
      ratio: { width: number; height: number } | null;
      file: MediaFile | null;
      backup: DetailBackup | null;
    }
  /** view：真文件交给系统的 PDF 预览直接显示的地址；pages：还没有文件时（样例）排好的前几页，每页第一行是这页的标题 */
  | { kind: 'pdf'; id: number; view: string | null; pages: string[][]; pageCount: number; trouble?: string; backup?: DetailBackup }
  | { kind: 'md'; id: number; text: string; trouble?: string; backup?: DetailBackup };

const isString = (v: unknown): v is string => typeof v === 'string';
const UNCAPTIONED: readonly unknown[] = ['login', 'unread', 'unopened'] satisfies Uncaptioned[];
const FILE_STATES: readonly string[] = ['done', 'pending', 'failed', 'remote', 'gone'] satisfies NoteFileState[];

/** 文件名和下没下要么都写、要么都不写；只写一样、写的不认识算读不懂（undefined） */
function parseFile({ file: name, state, error = null }: Record<string, unknown>): MediaFile | null | undefined {
  if (name === undefined && state === undefined) return null;
  if (error !== null && !isString(error)) return undefined;
  return isString(name) && name !== '' && isString(state) && FILE_STATES.includes(state) ? { name, state: state as NoteFileState, error } : undefined;
}

function parseLine(raw: unknown): TranscriptLine | null {
  return isFields(raw) && isString(raw.at) && isString(raw.text) ? { at: raw.at, text: raw.text } : null;
}

export function parseMedia(body: unknown): MediaDetail | null {
  if (!isFields(body) || !isInteger(body.id)) return null;
  const id = body.id;
  if (body.kind === 'video') {
    const lines = (body.lines === undefined ? [] : Array.isArray(body.lines) ? body.lines : [null]).map(parseLine);
    const transcript = body.transcript === undefined ? null : parseTranscript(body.transcript);
    const summary = body.summary === undefined ? '' : isString(body.summary) ? body.summary : null;
    // 后台给不出能放的地址时写空字（YouTube 不下、在嵌着的官方播放器里放，YouTube这条线第 05 张），和不写一样当 null
    const play = body.play === undefined || body.play === '' ? null : isString(body.play) ? body.play : undefined;
    // 嵌着放的只认本机中转页（http://127.0.0.1:<端口>/…），别的地址算读不懂
    const embed = body.embed === undefined ? null : isString(body.embed) && /^http:\/\/127\.0\.0\.1:\d+\//.test(body.embed) ? body.embed : undefined;
    const ratio = parseSized(body.ratio);
    const file = parseFile(body);
    const uncaptioned = body.uncaptioned === undefined ? null : UNCAPTIONED.includes(body.uncaptioned) ? (body.uncaptioned as Uncaptioned) : undefined;
    const link = body.link === undefined ? null : isString(body.link) && body.link.startsWith('https://') ? body.link : undefined;
    const bad = lines.some((one) => one === null) || (body.transcript !== undefined && transcript === null) || uncaptioned === undefined || link === undefined;
    if (bad || summary === null || play === undefined || embed === undefined || ratio === undefined || file === undefined) return null;
    const backup = body.backup === undefined ? null : parseDetailBackup(body.backup);
    return { kind: 'video', id, summary, transcript, uncaptioned, link, lines: lines as TranscriptLine[], play, embed, ratio, file, backup };
  }
  // 搜不到里面的字之类，写给用户看的一句话（电脑上的文件第 03 张）；没有不写
  const trouble = body.trouble === undefined ? {} : isString(body.trouble) ? { trouble: body.trouble } : undefined;
  if (trouble === undefined) return null;
  // 原件只在备份里（电脑上的文件第 05 张）；读不懂只是没有「从备份恢复」
  const original = body.backup === undefined ? null : parseDetailBackup(body.backup);
  const lost = original ? { backup: original } : {};
  if (body.kind === 'pdf') {
    const pages = body.pages === undefined ? [] : body.pages;
    const view = body.view === undefined ? null : isString(body.view) ? body.view : undefined;
    if (!Array.isArray(pages) || !pages.every((page) => Array.isArray(page) && page.every(isString)) || !isCount(body.page_count) || view === undefined) return null;
    return { kind: 'pdf', id, view, pages: pages as string[][], pageCount: body.page_count, ...trouble, ...lost };
  }
  if (body.kind === 'md' && isString(body.text)) return { kind: 'md', id, text: body.text, ...trouble, ...lost };
  return null;
}

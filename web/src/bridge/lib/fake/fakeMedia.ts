// 假外框的视频、文件详情（第 1 段第 33 张工单，mediaProtocol.ts）：GET 回这一条的简介和文字稿、PDF 的页、MD 的全文。
// 后台还不收视频和文件，这份只在检查里用（docs/adr/0007）。
// 拖进窗口的文件（take）照收进来的样子编一条：MD 读出全文（摘要网页那边按 Obsidian 的写法取好了一起给）；PDF、视频给一个只在这次打开的页面里能用的地址（不存盘、不上传），
// 视频的时长、画面比例由浏览器读出来再补上（读完说这一条变了）。
// 多集的哔哩哔哩视频（哔哩哔哩这条线第 07 张）：检查放的那份详情写 parts，每一集带着自己的文字稿（transcript）、下好以后放哪个地址（clip）；
// 窗口要第几集（part），这里照那一集的样子拼（episode），没写就是详情里写的那一集。
import { MEDIA_PATH } from '../mediaProtocol';
import type { WireItem } from '../protocol';
import type { FakeDropped } from './fakeLocalFiles';
import type { FakeReply } from './fakePages';
import type { WireMedia } from './prototypeMedia';

export interface FakeMedia {
  answer(method: string, path: string, params: URLSearchParams): FakeReply | null;
  set(details: Map<number, WireMedia>): void;
  /** 这一条的详情（回给窗口的那样）；没有是 null */
  get(id: number): WireMedia | null;
  /** 给一条加上视频详情（加进来的抖音视频，抖音这条线第 03 张） */
  put(detail: WireMedia): void;
  /** 拖进来的一个文件：编好的那一条（列表里的样子）；视频的时长读出来以后叫 later */
  take(one: FakeDropped, id: number, now: Date, later: (patch: (item: WireItem) => WireItem) => void): Promise<WireItem>;
}

const two = (n: number) => String(n).padStart(2, '0');
/** 「12 MB」：按 1000 进位，和访达一样 */
export const sizeText = (n: number) => (n >= 1e9 ? `${(n / 1e9).toFixed(1)} GB` : n >= 1e6 ? `${Math.round(n / 1e6)} MB` : `${Math.max(1, Math.round(n / 1e3))} KB`);
/** 「4:05」「1:02:03」 */
export const clockText = (seconds: number) => {
  const t = Math.round(seconds);
  const h = Math.floor(t / 3600);
  const m = Math.floor((t % 3600) / 60);
  return h ? `${h}:${two(m)}:${two(t % 60)}` : `${m}:${two(t % 60)}`;
};

type WirePart = Record<string, unknown> & { page: number };

/** 多集的：照要看的那一集拼成一份，地址里的第几集跟着换；只有一集的原样 */
export function episode(one: WireMedia, asked: number | null): WireMedia {
  const parts = Array.isArray(one.parts) ? (one.parts as WirePart[]) : [];
  const part = parts.find((each) => each.page === asked) ?? parts.find((each) => each.page === one.page);
  if (!part) return one;
  const { title: _, seconds: __, page, ...own } = part;
  const at = (address: unknown) => (typeof address === 'string' ? { address: address.replace(/([?&]p=)\d+/, `$1${page}`) } : null);
  const [player, link] = [at(one.player), at(one.link)];
  return { ...one, ...own, page, ...(player && { player: player.address }), ...(link && { link: link.address }) };
}

export function fakeMedia(): FakeMedia {
  let details = new Map<number, WireMedia>();
  return {
    set(next) {
      details = next;
    },
    get: (id) => details.get(id) ?? null,
    put(detail) {
      details.set(detail.id, detail);
    },
    answer(method, path, params) {
      if (path !== MEDIA_PATH) return null;
      if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      const one = details.get(Number(params.get('id')));
      const part = params.get('part');
      return one ? { status: 200, body: episode(one, part === null ? null : Number(part)) } : { status: 404, body: { error: '没有这一条' } };
    },
    async take({ file, kind, summary = '' }, id, now, later) {
      const name = file.name;
      const ext = (name.split('.').pop() ?? '').toUpperCase();
      const title = name.replace(/\.[^.]+$/, '');
      const base: WireItem = {
        id,
        source: kind === 'video' ? 'video' : 'file',
        url: '',
        author_handle: '',
        author_name: '',
        lead: title,
        published_at: now.toISOString(),
        saved_at: now.toISOString(),
        read: false,
      };
      if (kind === 'md') {
        const text = await file.text();
        details.set(id, { id, kind: 'md', text });
        return { ...base, file: { name, ext, size: sizeText(file.size), summary } };
      }
      const url = URL.createObjectURL(file);
      if (kind === 'pdf') {
        // 名字里带「扫描」的照扫描件给（搜不到里面的字那一句要有地方看）
        const trouble = name.includes('扫描') ? { trouble: '文件中没有可识别的文字（可能是扫描件），其内容无法搜索。' } : {};
        details.set(id, { id, kind: 'pdf', view: url, page_count: 1, ...trouble });
        return { ...base, file: { name, ext, size: sizeText(file.size) } };
      }
      // 和后台一样：带着原文件名（能点「转写」）；avi、mkv 当苹果系统放不了的，不给能放的地址
      details.set(id, { id, kind: 'video', play: /^(AVI|MKV)$/.test(ext) ? '' : url, file: file.name, state: 'done' });
      // 时长、画面比例、封面浏览器读出来再补上（后台的封面是列表看到时现做，这里拿第一帧画一张）
      const probe = document.createElement('video');
      probe.preload = 'auto';
      probe.onloadeddata = () => {
        const { videoWidth: width, videoHeight: height } = probe;
        const canvas = Object.assign(document.createElement('canvas'), { width, height });
        const paint = canvas.getContext('2d');
        if (!width || !height || !paint) return;
        paint.drawImage(probe, 0, 0);
        const cover = { src: canvas.toDataURL('image/jpeg'), width, height };
        later((item) => (item.video ? { ...item, video: { ...item.video, cover } } : item));
      };
      probe.onloadedmetadata = () => {
        const ratio = probe.videoWidth && probe.videoHeight ? { width: probe.videoWidth, height: probe.videoHeight } : undefined;
        const was = details.get(id);
        if (was && ratio) details.set(id, { ...was, ratio });
        if (Number.isFinite(probe.duration)) later((item) => (item.video ? { ...item, video: { ...item.video, duration: clockText(probe.duration) } } : item));
      };
      probe.src = url;
      return { ...base, video: { title, file: { ext, size: sizeText(file.size) } } };
    },
  };
}

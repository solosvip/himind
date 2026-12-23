// 看大图开着哪一组（第 1 段第 20 张工单）：放在页面外面，谁都能叫 viewImages 打开（详情里点图），
// 画它的那一层（ImageViewer）用 useSyncExternalStore 订阅。关的时候先标 leaving，那一层把缩回去的动画放完再 goneViewer 拿掉。
import type { DetailMedium, Post } from '../../bridge';
import { articleFrom, articleMedia, imagesIn, imagesOf, postFrom, type ViewFromPlace, type ViewImage } from './viewerModel';

export type Viewing = {
  id: number;
  images: readonly ViewImage[];
  /** 打开时是第几张 */
  index: number;
  /** 点的那张缩略图：从它放大出来，关的时候缩回它 */
  from: ViewFromPlace | null;
  /** 关掉以后焦点还给谁 */
  returnFocus: HTMLElement | null;
  leaving: boolean;
};

let open: Viewing | null = null;
let nextId = 1;
const listeners = new Set<() => void>();
const set = (next: Viewing | null) => {
  open = next;
  for (const listener of listeners) listener();
};

export const viewerStore = {
  snapshot: () => open,
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => {
      listeners.delete(listener);
    };
  },
};

/** 看大图：从第 index 张开始；from 是点的那张缩略图（或它在窗口里的那一块） */
export function viewImages(images: readonly ViewImage[], index: number, from: ViewFromPlace | null) {
  if (images.length === 0) return;
  const active = document.activeElement;
  const returnFocus = active instanceof HTMLElement && active !== document.body ? active : from instanceof HTMLElement ? from : null;
  set({ id: nextId++, images, index: Math.min(Math.max(0, index), images.length - 1), from, returnFocus, leaving: false });
}

/** 看这一条推文的大图：从 post.media 里的第 media 张开始（视频、动图、没下好的不算进去） */
export function viewPost(post: Post, media: number, from: HTMLElement | null, item?: number) {
  const start = postFrom(post, media, item);
  if (start) viewImages(start.images, start.index, from);
}

/** 看这一条推文里长文的大图：从点的那张（medium，封面或正文里的插图）开始，长文里的图一张张翻（待定第 42 张） */
export function viewArticle(post: Post, medium: DetailMedium, from: HTMLElement | null, item?: number) {
  const start = articleFrom(post, medium, item);
  if (start) viewImages(start.images, start.index, from);
}

/** 详情重新读过（在看大图里下了、删了一张）：开着的看大图里同一个文件的那几张换成新的地址和下没下（下载与导出第 03 张）。
 *  删了以后改从原网站看：导出要从原网站取，翻走再翻回来也照原网站的画（本机那份已经没了）。图换地址时浏览器先留着旧的那张，画面不闪 */
export function refreshViewer(post: Post, item: number) {
  if (!open) return;
  const fresh = new Map<string, ViewImage>();
  const article = post.article ? imagesIn(articleMedia(post.article), post.authorHandle, post.publishedAt, item).images : [];
  for (const one of [...imagesOf(post, item).images, ...article]) if (one.file) fresh.set(one.file.name, one);
  let changed = false;
  const images = open.images.map((old) => {
    const now = old.file?.item === item ? fresh.get(old.file.name) : undefined;
    if (!now || (now.src === old.src && now.file?.state === old.file?.state)) return old;
    changed = true;
    return { ...old, src: now.src, remote: now.remote, file: now.file };
  });
  if (changed) set({ ...open, images });
}

/** 关掉（缩回去的动画放完才真的拿掉） */
export function closeViewer() {
  if (open && !open.leaving) set({ ...open, leaving: true });
}

/** 缩回去放完了，拿掉 */
export function goneViewer(id: number) {
  if (open?.id === id) set(null);
}

/** 看大图开着（关到一半的也算） */
export const viewerOpen = () => open !== null;

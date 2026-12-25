// 多集的视频看第几集（哔哩哔哩这条线第 07 张）：点一集换成那一集，下好的直接放；没下的、没下成的先下，下完还停在它上面就接着放；
// 在下的点了，也是下完接着放。只换着看不改资料库，点了下载才登记（后台 Library+BiliVideo）。
// 看到第几集在 himind 开着的时候记着：去别处看一眼再回来，还是那一集。
import { useState } from 'react';
import type { MediaDetail, Shell, VideoPart } from '../../bridge';
import { downloadFile } from '../../media-files';

type VideoMedia = Extract<MediaDetail, { kind: 'video' }>;

/** 每一条看到第几集 */
const seen = new Map<number, number>();

/** 这一条要看第几集：没挑过是 null，照后台的（存的时候在看的那一集） */
export function useSeenEpisode(item: number): [number | null, (page: number) => void] {
  const [page, setPage] = useState<number | null>(seen.get(item) ?? null);
  return [page, (next) => (seen.set(item, next), setPage(next))];
}

export interface EpisodeRun {
  /** 一集一行；刚点了下载、后台还没说的先当在下 */
  parts: VideoPart[];
  /** 眼前这一集 */
  page: number | null;
  /** 眼前这个文件下完（换过来）就接着放 */
  waiting: string | null;
  /** 记着：这个文件一放得了就放；null 是不放了（已经放起来了、改看在线的） */
  wait(file: string | null): void;
  /** 换到这一集，要下的开始下 */
  choose(part: VideoPart): void;
}

export function useEpisodes(shell: Shell, item: number, media: VideoMedia | null, [picked, pick]: [number | null, (page: number) => void]): EpisodeRun {
  const [waiting, wait] = useState<string | null>(null);
  const [going, setGoing] = useState<ReadonlySet<string>>(new Set());
  const parts = (media?.parts ?? []).map((one): VideoPart =>
    going.has(one.file) && (one.state === 'remote' || one.state === 'failed') ? { ...one, state: 'pending', error: null, progress: null } : one,
  );
  const page = parts.some((one) => one.page === picked) ? picked : (media?.page ?? null);
  const download = (file: string) => {
    const stop = () => setGoing((now) => new Set([...now].filter((one) => one !== file)));
    setGoing((now) => new Set(now).add(file));
    // 没开始下（不下工具、后台不收）时叫 refused；下完了、没下成时整个做完
    void downloadFile(shell, { item, name: file }, '视频', () => (stop(), wait((now) => (now === file ? null : now)))).then(stop);
  };
  return {
    parts,
    page,
    waiting,
    wait,
    choose(part) {
      pick(part.page);
      if (part.state === 'gone') return;
      wait(part.file);
      if (part.state === 'remote' || part.state === 'failed') download(part.file);
    },
  };
}

// 假外框照后台的样子管 YouTube 工具（app/Sources/Agent/YouTubeTools/YouTubeTools.swift，YouTube这条线第 08 张）：
// 一开始没下（missing）。设置里点「下载」、详情里答应了再点「转写」都开始下：每隔 wait 毫秒走一截（35% → 70% → 下好），
// held 是 true 时停在在下，改回 false 接着下完；failure 写了就当没下成（头一回是 failed，已经下好的检查更新没成是 ready 带 error）。
// 点「检查更新」：先停一截「正在检查更新」（progress 0），newer 写了就照下一回换成它，没写照旧、只刷新看过的时间。
// 转写那边（fakeVideo.ts）用 prepare 等它下好，下到几成交给它写进那一行。
import type { FakeReply } from './fakePages';

export interface FakeYouTubeToolsControls {
  wait: number;
  held: boolean;
  failure: string | null;
  /** 检查更新时 GitHub 上有的新版；null 是已是最新 */
  newer: { ytdlp: string; deno: string } | null;
  /** 叫过做什么（按先后） */
  asked: ('download' | 'update')[];
}

type Status = { state: 'missing' | 'downloading' | 'ready' | 'failed'; progress: number; error?: string; ytdlp?: string; deno?: string; checked_at?: string };

export const FAKE_YOUTUBE_TOOLS = { ytdlp: '2026.12.12', deno: '2.9.9' };
/** 点「转写」时要先下（和后台 YouTubeToolsAPI.need 一样） */
export const FAKE_YOUTUBE_TOOLS_NEED = '转写 YouTube 视频要先下载 YouTube 工具（约 80 MB），只下这一次，以后 himind 自己更新';
const PATH = '/v1/youtube-tools';

export function fakeYouTubeTools(online: () => boolean) {
  const controls: FakeYouTubeToolsControls = { wait: 300, held: false, failure: null, newer: null, asked: [] };
  let have: { ytdlp: string; deno: string; checked: string } | null = null;
  let error: string | null = null;
  let progress = 0;
  let job: Promise<boolean> | null = null;
  const watchers = new Set<(progress: number) => void>();

  const status = (): Status => ({
    state: job ? 'downloading' : have ? 'ready' : error ? 'failed' : 'missing',
    progress: job ? progress : 0,
    ...(error && { error }),
    ...(have && { ytdlp: have.ytdlp, deno: have.deno, checked_at: have.checked }),
  });
  const pause = () => new Promise<void>((resolve) => setTimeout(resolve, controls.wait));
  const advance = (value: number) => {
    progress = value;
    for (const watcher of [...watchers]) watcher(value);
  };

  /** 下一回（头一回下，或者换新版）：走完回下好没有 */
  function begin(update: boolean): Promise<boolean> {
    if (job) return job;
    progress = 0;
    job = (async () => {
      await pause();
      const next = update ? controls.newer : FAKE_YOUTUBE_TOOLS;
      if (next) {
        for (const step of [0.35, 0.7]) {
          advance(step);
          await pause();
        }
      }
      while (controls.held) await new Promise((resolve) => setTimeout(resolve, 50));
      job = null;
      if (controls.failure) {
        error = controls.failure;
        return have !== null;
      }
      error = null;
      const versions = next ?? have!;
      have = { ytdlp: versions.ytdlp, deno: versions.deno, checked: new Date().toISOString() };
      if (update) controls.newer = null;
      return true;
    })();
    return job;
  }

  /** 转写要用了：下好了直接回 true；没下好就下（用户已经答应了），onProgress 收到下到几成；没下成回 false */
  async function prepare(onProgress: (progress: number) => void): Promise<boolean> {
    if (have && !job) return true;
    watchers.add(onProgress);
    try {
      return await begin(false);
    } finally {
      watchers.delete(onProgress);
    }
  }

  function handle(method: string, path: string, body: string | undefined): FakeReply | null {
    if (path !== PATH) return null;
    if (!online()) return { status: 0, body: { error: '无法连接后台' } };
    if (method === 'GET') return { status: 200, body: status() };
    if (method !== 'POST') return { status: 405, body: { error: '只收 GET、POST' } };
    const { action } = JSON.parse(body ?? '{}') as { action?: unknown };
    if (action !== 'download' && action !== 'update') return { status: 400, body: { error: 'action 要写 download 或 update' } };
    controls.asked.push(action);
    if (action === 'download' || have) void begin(action === 'update');
    return { status: 200, body: status() };
  }

  return { controls, handle, prepare, ready: () => have !== null && !job, status };
}

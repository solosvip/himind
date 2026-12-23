// 文字稿跟着放到哪亮（2026-12-17 用户在问答台定的样子，YouTube这条线第 05 张）：文字稿要知道视频放到第几秒。
// 本机的 <video>（视频详情、小红书视频笔记、推文里的视频）照它自己的时间；嵌着的 YouTube 照中转页报来的时间（media-detail 的 useYouTubeEmbed）。
// 一打开还没放过时不亮（读出来是 null），放过一回以后停下也照停的那一秒亮。

export interface PlayClock {
  /** 放到第几秒；还没放过是 null */
  read(): number | null;
  /** 时间变了（在放、跳过去、停下、换了视频）叫一下 listener；回的是取消 */
  subscribe(listener: () => void): () => void;
}

/** 视频报时间、开始放、跳过去、换了片子时都要重读 */
const EVENTS = ['timeupdate', 'playing', 'seeked', 'emptied'] as const;

/** 本机的 <video>：find 每回现找（播放器会换掉里面的 video）；放过以后（played 不是空的）照它的 currentTime */
export function videoClock(find: () => HTMLVideoElement | null | undefined): PlayClock {
  return {
    read() {
      const video = find();
      return video && video.played.length > 0 ? video.currentTime : null;
    },
    subscribe(listener) {
      // 视频的这几样事件不往上冒，在 document 上抓捕获那一段；只认眼前要的那个视频
      const hear = (event: Event) => {
        if (event.target === find()) listener();
      };
      for (const name of EVENTS) document.addEventListener(name, hear, true);
      return () => {
        for (const name of EVENTS) document.removeEventListener(name, hear, true);
      };
    },
  };
}

/** 时间由用它的地方一回回告诉的（嵌着的 YouTube）：set(第几秒)，换了视频 set(null) */
export interface ManualClock extends PlayClock {
  set(at: number | null): void;
}

export function manualClock(): ManualClock {
  let at: number | null = null;
  const listeners = new Set<() => void>();
  return {
    read: () => at,
    subscribe(listener) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
    set(next) {
      if (next === at) return;
      at = next;
      for (const listener of [...listeners]) listener();
    },
  };
}

/** 跳到一句的开头时，播放器常停在它前面一点点（YouTube 按关键帧落点）：早这么多秒就算到了这一句 */
const LEAD = 0.1;

/** 放到第 at 秒时正在说的是第几句：开始时间不晚于它的最后一句；没放过、还没到第一句是 null（starts 从早到晚） */
export function nowSegment(starts: readonly number[], at: number | null): number | null {
  if (at === null) return null;
  let found: number | null = null;
  for (let k = 0; k < starts.length; k += 1) {
    if (starts[k]! > at + LEAD) break;
    found = k;
  }
  return found;
}

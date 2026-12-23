// 从文字稿的时间线点一个时间（视频转文字待定第 29 张）：文字稿在下面的属性表里、离视频远，
// 所以先把页面滚回那个视频（放在看得见的正中），再从那一秒开始放。视频照 视频/ 里的文件名认（VideoCell 标在播放器上的 data-video-file）。
// 只在 root（这一条的详情）里找；视频在收起的评论里、还没画出来时找不到，回 false。

/** root 里放这个文件的那个视频（文字稿跟着亮也照它找）；没画出来是 null */
export function videoOf(file: string, root: ParentNode): HTMLVideoElement | null {
  return [...root.querySelectorAll<HTMLVideoElement>('video[data-video-file]')].find((one) => one.dataset.videoFile === file) ?? null;
}

/** 滚到这个视频、从第 second 秒放；找不到这个视频回 false */
export function playFrom(file: string, second: number, root: ParentNode): boolean {
  const player = videoOf(file, root);
  if (!player) return false;
  player.scrollIntoView({ block: 'center' });
  player.currentTime = second;
  // 系统不让自己放（没有点过页面）时停在那一秒，点播放从那里放
  void player.play().catch(() => {});
  return true;
}

// 同一时间只放一个视频（待定第 26 张）：列表里的、详情里的都算在内。放起来一个，前面那个停下、停在原来的地方。
// 动图（没声音、自己循环）不归它管。
let playing: HTMLVideoElement | null = null;

/** 这个视频放起来了：前面在放的停下 */
export function startedPlaying(video: HTMLVideoElement) {
  if (playing && playing !== video && !playing.paused) playing.pause();
  playing = video;
}

/** 这个视频停了、不在页面上了 */
export function stoppedPlaying(video: HTMLVideoElement) {
  if (playing === video) playing = null;
}

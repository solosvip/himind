// 文字稿上的时间（第 33 张工单）：点一句跳到视频的那里。本机的文件直接跳；平台的视频用浏览器打开、从那一句开始。

/** 「01:05」「1:02:03」→ 秒 */
export function seconds(at: string): number {
  return at.split(':').reduce((sum, part) => sum * 60 + (Number(part) || 0), 0);
}

/** 平台的原视频从第几秒开始放的网址：YouTube 是 t=65s，哔哩哔哩是 t=65；别的平台不认，照原样 */
export function timedUrl(url: string, source: string, at: number): string {
  if (!url || at <= 0) return url;
  try {
    const u = new URL(url);
    if (source === 'youtube') u.searchParams.set('t', `${at}s`);
    else if (source === 'bili') u.searchParams.set('t', String(at));
    else return url;
    return u.toString();
  } catch {
    return url;
  }
}

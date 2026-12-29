// 假后台里的一套（提示词第 16 张）：先画两张参考图，再拿它们做成一段视频；全是编的。网址带 ?steps=1 才有。
import { DEAD_FILM, frames, written } from './filmSamples';
import { picture } from './pictures';
import { categoryOf, theirs, type WirePrompt } from './promptSamples';

/** 成品的编号；第 1、2 步接着往下减 */
export const SET_ID = 480_000;

export function sampleSteps(items: readonly { id: number }[], now = Date.now()): WirePrompt[] {
  const from = theirs(6, items), saved = new Date(now - 60_000).toISOString(), size = [1280, 720] as const, [width, height] = size;
  const image = (seed: number, name: string) => ({ url: `https://example.com/steps/${name}`, src: picture(seed, width, height), width, height });
  const beats = [[5, '[Image1] 的船长站在船头，雾很大。', '船长站在雾里'], [10, '[Image2] 的灯塔从雾里出现，灯扫过来。', '灯塔从雾里出现']] as const;
  const made: WirePrompt = {
    ...from, ...written({ beats }), id: SET_ID, kind: 'video', category: categoryOf('video', '剧情'), title: '雾里归航', model: 'Seedance 2.5', references: 2,
    slots: [], steps: [SET_ID - 1, SET_ID - 2], saved, starred: false,
    media: [
      { role: 'video', ...image(41, 'made.mp4'), seconds: 10, src: DEAD_FILM, frames: frames(41, 10, size, beats) },
      { role: 'cover', ...image(41, 'made.jpg') },
    ],
  };
  const step = (n: number, title: string, text: string): WirePrompt => {
    const one = image(41 + n, `${n}.jpg`);
    return {
      ...from, id: SET_ID - n, kind: 'image', category: categoryOf('image', '人像'), title, text, references: 0, slots: [], segments: [], saved, starred: false,
      media: [{ role: 'image', ...one, small: { src: one.src, width, height } }],
    };
  };
  return [made, step(1, '船长三视图', '老船长的三视图：正面、侧面、背面，深蓝毛衣，灰胡子，纯色底。'), step(2, '灯塔远景', '雾里的灯塔，红白条纹，灯亮着，海面平静，远景。')];
}

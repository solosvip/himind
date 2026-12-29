// 一条视频提示词的片子：有哪几段、墙上用哪一段、多长、剪成几截。
// 一段视频后面紧跟着的封面是它的；单独一张封面，是平台没给片子的一段。
import type { Prompt, PromptMedium } from '../../bridge';
import { clockText } from '../../shared';
import { cutsOf, type Cut } from './filmCuts';

export interface Clip {
  /** 原网站的地址：认是不是同一段 */
  url: string | null;
  /** 从哪放；还没下到电脑上的是原网站的地址，平台没给片子的是 null */
  src: string | null;
  /** 在电脑上了 */
  here: boolean;
  /** 多长；说不准的是 null */
  seconds: number | null;
  /** 画面多大；说不准的当它是 16:9 */
  width: number;
  height: number;
  sized: boolean;
  /** 从头到尾一格格的画面，at 是第几秒左右的 */
  frames: PromptMedium['frames'];
  cover: { src: string; width: number; height: number } | null;
  cuts: readonly Cut[];
}

export interface Film {
  clips: readonly Clip[];
  /** 墙上用第几段：在电脑上的头一段；一段都没有的是 -1 */
  main: number;
  /** 多长：墙上那一段的，没有视频的照字里写到第几秒；说不准的是 null */
  seconds: number | null;
}

/** 说不准多长的当它这么长 */
const UNKNOWN = 15;
const SHAPE = { width: 16, height: 9 };

/** 多长写成字：一分钟以上的写几分几秒 */
export const longText = (seconds: number): string => (seconds < 60 ? `${Math.max(1, Math.round(seconds))} 秒` : clockText(Math.round(seconds)));

type Filmed = Pick<Prompt, 'media' | 'segments'>;

function clipsOf({ media, segments }: Filmed): Clip[] {
  const clips: Clip[] = [], written = segments.at(-1)?.end ?? null;
  const add = (clip: Pick<Clip, 'url' | 'src' | 'here' | 'cover'> & { seconds: number | null; size: PromptMedium | null; frames?: Clip['frames'] }) => {
    const { size, frames = [], seconds, ...rest } = clip, sized = !!size?.width && !!size.height, long = seconds ?? written;
    const shape = sized ? { width: size!.width!, height: size!.height! } : SHAPE;
    clips.push({ ...rest, ...shape, frames, seconds: long, sized, cuts: cutsOf(long ?? UNKNOWN, segments) });
  };
  const picture = (one: PromptMedium | undefined) => {
    const src = one?.src ?? one?.url;
    return one && src ? { src, width: one.width ?? SHAPE.width, height: one.height ?? SHAPE.height } : null;
  };
  media.forEach((one, index) => {
    if (one.role === 'video') {
      const next = media[index + 1], cover = next?.role === 'cover' ? next : undefined, size = one.width && one.height ? one : (cover ?? null);
      add({ url: one.url, src: one.src ?? one.url, here: one.src !== null, seconds: one.seconds, size, frames: one.frames, cover: picture(cover) });
    } else if (one.role === 'cover' && media[index - 1]?.role !== 'video') {
      add({ url: one.url, src: null, here: false, seconds: null, size: one, cover: picture(one) });
    }
  });
  const image = media.find((one) => one.role === 'image');
  if (!clips.length && image) add({ url: image.url, src: null, here: false, seconds: null, size: image, cover: picture(image) });
  return clips;
}

const films = new WeakMap<Filmed, Film>();

export function filmOf(prompt: Filmed): Film {
  const known = films.get(prompt);
  if (known) return known;
  const clips = clipsOf(prompt), tests: ((one: Clip) => boolean)[] = [(one) => one.frames.length > 0, (one) => one.here, (one) => one.src !== null, () => true];
  const main = tests.reduce((at, test) => (at >= 0 ? at : clips.findIndex(test)), -1), clip = clips[main];
  const seconds = clip ? clip.seconds : (prompt.segments.at(-1)?.end ?? null);
  const film = { clips, main, seconds };
  films.set(prompt, film);
  return film;
}

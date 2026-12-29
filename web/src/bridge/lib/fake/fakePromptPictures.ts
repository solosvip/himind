// 假后台里一条提示词能换成哪几张（提示词第 13 张，照后台 app/Sources/Agent/Prompts/Library+PromptChoices.swift 回）：
// 原文里先是一张六格的拼图、它自己的几张、一张横的，视频提示词再多一段视频；另有两张没下载。换上哪张，名单里就放那张的 media，换和撤在 fakePromptEdits.ts。
import { picture, sheet } from './pictures';
import type { WireMedium, WirePrompt } from './promptSamples';
import type { PictureTile } from '../promptPicturesProtocol';

export interface FakeChoice {
  url: string;
  tile?: PictureTile;
  film?: true;
  bare?: true;
  src: string;
  width: number;
  height: number;
  /** 换上以后放哪几样：拼图上的一格后面跟着整张，视频后面跟着封面 */
  media: WireMedium[];
}

export interface FakePictures {
  choices: FakeChoice[];
  missing?: number;
}

const ACROSS = 3, WIDE = 400, HIGH = 500, SPACE = 12;

function sheetChoices(id: number): FakeChoice[] {
  const url = `https://example.com/prompt/${id}/sheet.jpg`, whole = sheet(id, { across: ACROSS, down: 2, wide: WIDE, high: HIGH, space: SPACE });
  const drawn = { src: whole.src, width: whole.width, height: whole.height };
  return [
    ...whole.tiles.map((tile, n): FakeChoice => {
      const own = { src: picture(id + n, WIDE, HIGH), width: WIDE, height: HIGH };
      return { url, tile, ...drawn, media: [{ role: 'image', url, ...own, small: own }, { role: 'image', url, ...drawn, small: drawn, sheet: true }] };
    }),
    { url, ...drawn, media: [{ role: 'image', url, ...drawn, small: drawn }] },
  ];
}

/** 问过的那几条，它自己的是哪几张：换成别的以后，原文里还有它们 */
const owned = new Map<number, FakeChoice[]>();

/** 它自己的几张：图一张一样，视频连它的封面算一样；没下载的不列 */
function ownChoices({ id, media }: WirePrompt): FakeChoice[] {
  const known = owned.get(id);
  if (known) return known;
  const own = media.flatMap((one, n): FakeChoice[] => {
    const next = media[n + 1], cover = one.role === 'video' && next?.role === 'cover' ? next : undefined;
    const { src = one.src, width = 0, height = 0 } = cover ?? one;
    if (!src || !['image', 'video'].includes(one.role) || one.sheet || one.url.endsWith('/sheet.jpg')) return [];
    const film = one.role === 'video' && { film: true as const, ...(!cover && { bare: true as const }) };
    return [{ url: one.url, src, width, height, ...film, media: cover ? [one, cover] : [one] }];
  });
  if (own.length) owned.set(id, own);
  return own;
}

export function picturesOf(prompt: WirePrompt): FakePictures {
  const { id, kind } = prompt, url = (name: string) => `https://example.com/prompt/${id}/${name}`;
  const wide = { src: picture(id + 9, 1600, 900), width: 1600, height: 900 };
  const film: FakeChoice = {
    url: url('other.mp4'), film: true, ...wide,
    media: [{ role: 'video', url: url('other.mp4'), src: 'data:video/webm,', width: 1600, height: 900, seconds: 8, frames: [{ at: 4, src: wide.src }] },
      { role: 'cover', url: url('other.jpg'), ...wide }],
  };
  return {
    choices: [
      ...sheetChoices(id), ...ownChoices(prompt),
      { url: url('wide.jpg'), ...wide, media: [{ role: 'image', url: url('wide.jpg'), ...wide, small: wide }] },
      ...(kind === 'video' ? [film] : []),
    ],
    missing: 2,
  };
}

/** 墙上现在露着的是不是它 */
export const isShown = ({ media }: WirePrompt, { media: [first] }: FakeChoice) => {
  const lead = media.find((one) => one.role === 'video' && one.src) ?? media.find((one) => one.role !== 'reference');
  return lead?.url === first!.url && lead.src === first!.src;
};

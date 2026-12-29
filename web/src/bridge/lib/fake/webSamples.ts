// 假后台里存着的前端提示词（提示词第 15 张）：题目、字全是编的，画面是一格格渐变。网址带 ?webs=几条 才有，比这里多的照着一轮轮往下排。
// 有演示视频的、只有一张截图的、什么画面都没有的，各来一条。
import { DEAD_FILM, frames } from './filmSamples';
import { picture } from './pictures';
import { categoryOf, slotsIn, theirs, type WireMedium, type WirePrompt } from './promptSamples';

interface Sample {
  title: string;
  category: string;
  line: string;
  text: string;
  /** 演示视频多长；只有一张截图的不写，still 是 false 的连截图都没有 */
  seconds?: number;
  still?: false;
  model?: string;
  seen: number;
}

const SAMPLES: readonly Sample[] = [
  {
    title: '夜空灯塔', category: '三维', seconds: 20, model: 'GPT-6.2', seen: 0, line: '能拖着转、滚轮缩放的夜空灯塔。',
    text: '用 Three.js 做一座立在云上的灯塔。\n\n一、场景\n夜晚，云在脚下慢慢流。灯每 [6 秒] 扫一圈，照到的云变亮。\n\n二、操作\n拖着转，滚轮缩放，松手以后慢慢停下来。\n\n' +
      '三、要求\n一个 HTML 文件，双击就能打开。手机上也能拖。不要用现成的模型文件，全部用代码生成。',
  },
  {
    title: '纸飞机小游戏', category: '游戏', seconds: 8, seen: 3, line: '按住空格蓄力，看它能飞多远。',
    text: 'Build a one-button paper plane game. Hold space to charge, release to throw. Wind changes every [10 seconds]. Pencil-sketch look, no menus, ' +
      'the score is written on the horizon.',
  },
  {
    title: '唱片店官网', category: '网页', model: 'Claude', seen: 6, line: '一张唱片转到底，歌单跟着换。',
    text: '给[店名]做一页官网。整页只有一张慢慢转的唱片，往下滚，唱针往里走，右边的歌单跟着换。字用很细的无衬线，底色照唱片封面取。',
  },
  {
    title: '像素化转场', category: '动效', still: false, seen: 9, line: '换页时画面先碎成方块再拼回来。',
    text: 'Write a page transition that shatters the outgoing view into 24px blocks and reassembles them as the next one. 600ms, no libraries, respects ' +
      'reduced motion.',
  },
];

/** 第 n 条（从 0 数，越大越旧） */
export function sampleWeb(n: number, items: readonly { id: number }[], now = Date.now()): WirePrompt {
  const { title, category, line, text, seconds, still, model, seen } = SAMPLES[n % SAMPLES.length]!, round = Math.floor(n / SAMPLES.length);
  const size = [1280, 800] as const, [width, height] = size, url = `https://example.com/web/${n}`, seed = n * 5 + 2;
  const image: WireMedium = { url: `${url}.jpg`, src: picture(seed, width, height), width, height, role: seconds ? 'cover' : 'image' };
  const film: WireMedium = { role: 'video', url: `${url}.mp4`, width, height, seconds, src: DEAD_FILM, frames: frames(seed, seconds ?? 1, size, []) };
  return {
    ...theirs(n + 4, items), id: 460_000 - n, kind: 'web', category: categoryOf('web', category), title: round ? `${title}（${round + 1}）` : title,
    line, text, model, references: 0, slots: slotsIn(text), segments: [], media: still === false ? [] : seconds ? [film, image] : [image],
    saved: new Date(now - (seen + round * 60) * 86_400_000 - n * 60_000).toISOString(), starred: false,
  };
}

// 假后台里的合集（提示词第 07 张）：一条收藏里给了一长串提示词的那种，图片、视频、文字各一个。网址带 ?sets=几条 才有，字全是编的。
// 视频的一半有画面、一半什么都没有：真的长串多半没有配图。
import { DEAD_FILM } from './filmSamples';
import { picture } from './pictures';
import { categoryOf, samplePrompt, slotsIn, theirs, type WireMedium, type WirePrompt } from './promptSamples';

const DAYS: readonly (readonly [name: string, scene: string])[] = [
  ['立春', '冰面裂开第一道缝，底下的水在动'],
  ['雨水', '屋檐滴下第一串水，落进青石板的小坑里'],
  ['惊蛰', '远处一声闷雷，土里拱出一只小虫'],
  ['春分', '日影落在院子正中，把地分成两半'],
  ['清明', '细雨里的田埂，一个人撑着伞走远'],
  ['谷雨', '茶园起了雾，采茶的手停了一下'],
  ['立夏', '井水里泡着一只西瓜，蝉刚开始叫'],
  ['小满', '麦穗灌浆，风从这头推到那头'],
  ['芒种', '插秧的人倒着走，水田里是倒过来的天'],
  ['夏至', '正午的广场，影子全缩到脚底下'],
  ['小暑', '竹席上一把蒲扇，自己翻了个面'],
  ['大暑', '暴雨砸在晒谷场上，尘土先跳起来'],
  ['立秋', '第一片叶子落进水缸，荡出一个圆'],
  ['处暑', '渔船出港，岸上的人把手举过头顶'],
  ['白露', '草尖上的一颗水珠，里面倒着一座小屋'],
  ['秋分', '柿子压弯了枝，墙外伸进来一只手'],
  ['寒露', '大雁排成一行，从烟囱上方过去'],
  ['霜降', '菜叶边上一圈白霜，太阳出来就没了'],
  ['立冬', '灶膛里添一根柴，火光照亮半张脸'],
  ['小雪', '第一片雪，落在黑猫的背上'],
  ['大雪', '一行脚印通到门口，门开着一条缝'],
  ['冬至', '锅里的饺子翻了个身，窗上全是雾'],
  ['小寒', '腊梅开在墙角，雪从枝头滑下来'],
  ['大寒', '窗花后面，有人在贴一个福字'],
];

/** 每一类的合集叫什么、第几条写什么 */
const SETS = {
  image: {
    name: '二十四节气的画：一天一份提示词',
    title: (day: string, scene: string) => `${day}：${scene.split('，')[0]}`,
    text: (day: string, scene: string) =>
      `一张关于「${day}」的画：${scene}。\n\n笔法像旧年画，线条带一点毛边；颜色只用[主色]和纸的本色。画面下方三分之一留空，不写字，不要人脸。`,
    line: undefined,
  },
  video: {
    name: '二十四节气，每个拍十秒',
    title: (day: string, scene: string) => `${day}：${scene.split('，')[0]}`,
    text: (day: string, scene: string) => `「${day}」。${scene}。一个镜头拍完，机位很低，慢慢往前推。声音只留现场的，最后两秒停住不动。`,
    line: undefined,
  },
  text: {
    name: '二十四封节气来信，每封都有写法',
    title: (day: string) => `${day}那天写的信`,
    text: (day: string, scene: string) =>
      `替我写一封「${day}」这天寄出的信，收信人是[谁]。开头就写眼前看见的：${scene}。\n\n中间说一件今年还没做完的事，最后一句不许写祝福的话。全信不超过三百字。`,
    line: (day: string) => `借「${day}」这一天，给很久没联系的人写一封三百字的信。`,
  },
} as const;
const HOUR = 3_600_000;

/** 第 n 条的十秒，前后两格 */
const film = (n: number): WireMedium => ({
  role: 'video', url: `https://example.com/film/set/${n}.mp4`, src: DEAD_FILM, width: 1280, height: 720, seconds: 10,
  frames: [2.5, 7.5].map((at, k) => ({ at, src: picture(n, 320, 180 + k) })),
});

/** 三个合集，每个 count 条，都是一天半以前存的 */
export function sampleSets(count: number, items: readonly { id: number }[], now = Date.now()): WirePrompt[] {
  return (['image', 'video', 'text'] as const).flatMap((kind, which) => {
    const { name, title, text, line } = SETS[kind], origin = theirs(40 + which, items), saved = new Date(now - (36 + which) * HOUR).toISOString();
    return Array.from({ length: count }, (_, n): WirePrompt => {
      const [day, scene] = DAYS[n % DAYS.length]!, words = text(day, scene), round = Math.floor(n / DAYS.length), again = round ? `（${round + 1}）` : '';
      const media = kind === 'image' ? samplePrompt(400 + n, []).media.slice(0, 1) : kind === 'video' && n % 2 === 0 ? [film(n / 2)] : [];
      return {
        ...origin, id: 500_000 + which * 10_000 + n, kind, title: title(day, scene) + again, line: line?.(day), text: words,
        category: categoryOf(kind, { image: n % 4 === 1 ? '食物' : '插画', video: '风景', text: '写作' }[kind]), references: 0,
        slots: slotsIn(words), segments: [], media, saved, starred: n === 5, collection: name,
      };
    });
  });
}

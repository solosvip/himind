// 假后台里存着的提示词（提示词第 02 张）：字、题目、作者全是编的，图是照编号画的渐变（pictures.ts）。图片的二十来条，宽高照平时存得到的那些比例；
// 要更多时照这二十来条一轮轮往下排，字一样、图和编号不一样。分类和后台自带的一样（CoreDatabase+Migrations66.swift）。视频的在 filmSamples.ts，前端的在 webSamples.ts，文字的在 textSamples.ts，一套的在 stepSamples.ts。
import { picture } from './pictures';

interface Drawn {
  src: string;
  width: number;
  height: number;
}

export type WireMedium = Partial<Drawn> & {
  role: 'image' | 'video' | 'cover' | 'reference'; url: string; small?: Drawn; seconds?: number; frames?: { at: number; src: string }[];
  /** 整张拼图，前面那一张是从它上面切下来的 */
  sheet?: true;
};

/** 中文的那份；of 是原文里的第几处 */
export interface WireChinese {
  text: string;
  slots: { at: number; length: number; of: number }[];
  segments: { start: number; end: number; at: number; length: number }[];
}

export interface WirePrompt {
  id: number;
  kind: 'image' | 'video' | 'web' | 'text';
  category: number;
  /** 用户自己放进去的 */
  filed?: boolean;
  title: string;
  line?: string;
  text: string;
  /** 不是中文的；翻好的在 chinese */
  foreign?: boolean;
  chinese?: WireChinese;
  model?: string;
  references: number;
  slots: { at: number; length: number }[];
  segments: { start: number; end: number; at: number; length: number; line?: string }[];
  media: WireMedium[];
  item?: number;
  source: string;
  author: string;
  handle?: string;
  url: string;
  published: string;
  saved: string;
  starred: boolean;
  /** 在哪个合集里 */
  collection?: string;
  /** 做它以前要先做的几条 */
  steps?: number[];
  /** 什么时候移到废纸篓的 */
  trashed?: string;
}

export interface WireCategory {
  id: number;
  kind: WirePrompt['kind'];
  name: string;
  /** 「其他」 */
  rest?: boolean;
  /** 用户自己建的 */
  own?: boolean;
}

const NAMES = {
  image: ['产品', '食物', '微缩', '插画', '创意', '电影画面', '海报', '信息图', '人像', '其他'],
  video: ['动作', '剧情', '动画', '灾难', '运镜', '风景', '产品', '微缩', '人群拼图', '其他'],
  text: ['写作', '翻译与阅读', '思考', '编程与设计', '其他'],
  web: ['网页', '三维', '动效', '游戏', '界面', '其他'],
} as const;
export const PROMPT_CATEGORIES: readonly WireCategory[] = (['image', 'video', 'text', 'web'] as const)
  .flatMap((kind) => NAMES[kind].map((name) => ({ kind, name })))
  .map((one, n) => ({ id: n + 1, ...one, ...(one.name === '其他' && { rest: true }) }));
export const categoryOf = (kind: string, name: string) => PROMPT_CATEGORIES.find((one) => one.kind === kind && one.name === name)!.id;

/** 题目、哪一类、配图的宽高（几张的写几组）、字；方括号里的是留给人换的 */
type Sample = readonly [
  title: string, category: (typeof NAMES.image)[number], sizes: readonly (readonly [number, number])[], text: string,
  /** seen：几天前存的 */
  more: { model?: string; references?: number; seen: number },
];

const LONG = `A quiet greenhouse at dawn, shot from the doorway. Rows of [PLANT] climb the iron frame, their leaves wet with condensation.

Foreground: a zinc watering can, slightly out of focus, one drop hanging from the spout.
Middle: a narrow brick path, moss between the bricks, a folded wool coat left on a wooden stool.
Background: fogged glass, the first sun turning it pale gold, the silhouette of a single [ANIMAL] outside.

Light: low side light from the left, no flash, long soft shadows, air visible in the beams.
Lens: 50mm, f/2.8, eye level, the horizon exactly on the lower third.
Colour: muted green, brass, milk white. Nothing saturated except the [PLANT] itself.
Texture: real film grain, faint halation around the brightest panes, no digital sharpening.

Leave the upper right third empty so a headline can sit there. Do not add text, logos or people. Keep every vertical line of the frame perfectly straight.
If the scene feels too tidy, scatter a few fallen leaves on the bricks, but never more than five.
The watering can must stay the closest object to the camera at all times.
Render it as one still photograph, not as an illustration, with the kind of patience you would see in a botanical archive from the 1960s.`;

const CARD = `{
  "scene": "a paper city folded out of one sheet",
  "subject": "[CITY]",
  "layers": ["river", "old town", "hills", "clouds"],
  "light": "single lamp from the upper left",
  "palette": ["ivory", "ink blue", "a little vermilion"],
  "camera": "45 degrees from above, 85mm",
  "avoid": ["text", "people", "glossy surfaces"]
}`;

const SAMPLES: readonly Sample[] = [
  ['晨雾里的温室', '电影画面', [[1600, 1067]], LONG, { model: 'GPT Image 2', seen: 0 }],
  ['把一座城折成纸', '创意', [[1024, 1536]], CARD, { model: 'GPT Image 2', seen: 1 }],
  ['拆开来的老相机', '产品', [[1200, 1200]],
    'Exploded view of a [PRODUCT], every part floating in perfect order along one axis, matte grey background, soft studio light from ' +
      'above, thin callout lines without any words, 8k product photography.', { seen: 1 }],
  ['碗里的四季', '食物', [[1080, 1350]],
    '俯拍一只青瓷碗，碗里盛着[季节]的山：米饭堆成雪山，海苔剪成松林，一小片腌萝卜当太阳。木桌，侧光，热气往左飘。画面干净，不要筷子。', { model: 'Seedream', seen: 2 }],
  ['火柴盒里的书店', '微缩', [[1536, 1024], [1024, 1024], [1024, 1536]],
    'A complete second-hand bookshop built inside an open matchbox. Warm lamp, ladders, a sleeping cat no bigger than a grain of rice. ' +
      'Macro lens, shallow depth of field, dust in the light.', { seen: 3 }],
  ['雨夜便利店', '电影画面', [[1920, 1080]],
    '雨夜，街角的便利店，暖黄的灯从玻璃里透出来，积水里全是倒影。一个人撑着透明的伞站在门口，背对镜头。低机位，长焦，胶片颗粒，色调偏青，只有店里是暖的。', { model: 'Midjourney', seen: 5 }],
  ['会呼吸的山', '插画', [[1400, 1050]],
    'Ink wash mountains that look like a sleeping giant, breathing slowly. One red bird. Generous empty space on the right, rice paper ' +
      'texture.', { seen: 9 }],
  ['唱片封面：[乐队名]', '海报', [[1200, 1200]],
    'Album cover for [BAND], a single velvet curtain parting to reveal the sea. Bold centred type, two colours only: deep [COLOR] and ' +
      'cream. Slight print misregistration, worn corners.', { model: 'GPT Image 2', seen: 11 }],
  ['咖啡是怎么来的', '信息图', [[1080, 1920]],
    '竖版信息图，从上到下七步讲一颗咖啡豆怎么变成一杯咖啡：开花、结果、采摘、水洗、晒干、烘焙、冲煮。每一步一幅小画加一行字，线条细，颜色只用咖啡棕、奶白和一点叶绿。', { model: 'GPT Image 2', seen: 12 }],
  ['窗边的手艺人', '人像', [[1024, 1365]],
    'Portrait of a [CRAFT] maker at the window, hands in focus, face slightly soft. North light, linen apron, tools hung in order ' +
      'behind. 85mm, f/2, honest skin texture.', { seen: 14 }],
  ['云做的家具', '创意', [[1500, 1000]],
    '一张用云做的沙发，摆在空旷的水泥房间里，边缘一直在往外散。清晨的光从高窗斜着进来，影子很淡。写实摄影，超高细节。', { model: 'Seedream', seen: 16 }],
  ['香水瓶与海浪', '产品', [[1024, 1280], [1280, 1024]],
    'Perfume bottle standing in a frozen wave, the water curling around the glass without touching it. Backlit, high key, crisp caustics ' +
      'on the table. Label blank.', { references: 1, seen: 18 }],
  ['野餐垫上的城市', '微缩', [[1920, 1080]],
    '一整块野餐垫就是一座城：格子是街道，三明治是楼，草莓是红绿灯，黄油刀是高架桥。小人在中间走。俯拍 45 度，正午，影子短。', { seen: 19 }],
  ['旧报纸上的鲸', '插画', [[1000, 1400]],
    'A blue whale drawn over an old newspaper page, the columns of print bending like water around it. Pencil, gouache, coffee stains. ' +
      'The headline stays unreadable.', { seen: 21 }],
  ['面包剖面图', '信息图', [[1600, 900]],
    '把一只可颂从中间切开，像地质剖面图那样标出每一层：黄油、面团、空气。左边实物，右边线稿，标注用细线拉出来，字留空。', { model: 'GPT Image 2', seen: 24 }],
  ['电影开场那一秒', '电影画面', [[2100, 900]],
    'Opening frame of a film that does not exist: a lone [VEHICLE] crossing a salt flat at blue hour, headlights on, dust hanging behind ' +
      'it. Anamorphic, 2.33:1, horizon in the lower quarter, no text.', { model: 'Midjourney', seen: 26 }],
  ['一杯会下雪的可可', '食物', [[1080, 1080]],
    'Hot cocoa in a glass mug, tiny snowfall happening only above the foam. Dark wood, single candle, the marshmallow shaped like a ' +
      'small house.', { seen: 28 }],
  ['印章风格的动物', '插画', [[1200, 900]],
    '把[动物]刻成一方朱文印章，笔画就是它的轮廓，印泥不匀，边角有残。宣纸底，正中，四周留白。', { seen: 31 }],
  ['节日贺卡：[节日]', '海报', [[1050, 1500]],
    '一张竖版贺卡，主题是[节日]。上半是剪纸一样层层叠叠的窗格，下半留白写字。颜色从[颜色]渐到米白，烫金细线，纸有纹理。', { model: 'GPT Image 2', seen: 33 }],
  ['齿轮森林', '创意', [[1536, 1024]],
    'A forest where every trunk is a stack of brass gears, moss growing in the teeth. Mist, morning, one path of light. Photoreal, no ' +
      'steam, no people.', { seen: 36 }],
  ['站台上的背影', '人像', [[1024, 1536]],
    '空站台，一个人背着[乐器]，风把大衣下摆吹起来。列车刚开走，尾灯还在远处。灰蓝色调，中画幅，颗粒细。', { model: 'Midjourney', seen: 38 }],
  ['手表里的齿轮城', '微缩', [[1200, 1500]],
    'Inside an open pocket watch, a tiny city lives between the gears: trams on the balance spring, lamps on the jewels. Macro, dark ' +
      'velvet, one warm highlight.', { references: -1, seen: 41 }],
  ['书脊上的风景', '创意', [[1800, 1200]],
    '一排旧书，书脊拼起来是一整幅海岸线的风景。书的高矮不齐，画却是连着的。平视，柔光，木架。', { seen: 43 }],
  ['辣椒酱的广告', '产品', [[1080, 1350]],
    'A jar of chilli sauce shot like a volcano: glowing from inside, thin smoke, black basalt around it. Hero angle from below, label ' +
      'reads [BRAND].', { model: 'Seedream', seen: 46 }],
  ['潮汐时刻表', '信息图', [[1100, 1650]],
    '把一天的潮汐画成一张时刻表：二十四格，每格是同一段海岸，水位高低不同。蓝色只用两种，字小、对齐、好读。', { seen: 49 }],
  ['灯塔看守人的早餐', '食物', [[1500, 1125]],
    'Breakfast of a lighthouse keeper: enamel plate, fried egg like a small sun, black coffee, a logbook open at yesterday. Window full ' +
      'of fog. 35mm film.', { seen: 52 }],
];

/** 看得见的那几位作者，全是编的 */
const PEOPLE = [
  ['纸上看山', 'paper_hills'], ['Mira Okonjo', 'mira_makes'], ['阿柚今天也画画', 'yuzu_draws'], ['Slow Lens', 'slowlens'], ['小满工作室', 'xiaoman_lab'],
] as const;
const DAY = 86_400_000;
/** 最新那条的编号，往旧的一条条减 */
const FIRST = 100_000;

export const slotsIn = (text: string) => [...text.matchAll(/\[[^\]\n"]{1,16}\]/g)].map((one) => ({ at: one.index, length: one[0].length }));
const drawn = (seed: number, [width, height]: readonly [number, number]): Drawn => ({ src: picture(seed, width, height), width, height });

/** 第 n 条从哪来、谁写的；items 是假后台里的收藏，挨个当它们的出处 */
export function theirs(n: number, items: readonly { id: number }[]) {
  const [author, handle] = PEOPLE[n % PEOPLE.length]!;
  return {
    item: items[n % Math.max(1, items.length)]?.id, source: 'x', author, handle, url: `https://x.com/${handle}/status/${9_000 + n}`,
    published: new Date(Date.UTC(2026, 9, 28 - (n % 27), 3)).toISOString(),
  };
}

/** 第 n 条（从 0 数，越大越旧） */
export function samplePrompt(n: number, items: readonly { id: number }[], now = Date.now()): WirePrompt {
  const [title, category, sizes, text, more] = SAMPLES[n % SAMPLES.length]!;
  const round = Math.floor(n / SAMPLES.length);
  const media: WireMedium[] = sizes.map((size, k) => {
    const small = drawn(n * 3 + k, size);
    return { role: 'image', url: `https://example.com/prompt/${n}/${k}.jpg`, ...small, small };
  });
  if (more.references === 1) media.push({ role: 'reference', url: `https://example.com/prompt/${n}/ref.jpg`, ...drawn(n * 3 + 7, [900, 900]) });
  return {
    ...theirs(n, items), id: FIRST - n, kind: 'image', category: categoryOf('image', category),
    title: round ? `${title}（${round + 1}）` : title, text, model: more.model, references: more.references ?? 0, slots: slotsIn(text), segments: [], media,
    saved: new Date(now - more.seen * DAY - round * 60 * DAY - n * 60_000).toISOString(), starred: n % 9 === 3,
  };
}

/** 平时存着这么多条：每样各来一条 */
export const USUAL = SAMPLES.length;

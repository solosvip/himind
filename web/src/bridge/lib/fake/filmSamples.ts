// 假后台里存着的视频提示词（提示词第 03 张）：题目、字全是编的，画面是一格格渐变。网址带 ?films=几条 才有，比这里多的照着一轮轮往下排。
// 各种都来一条：照时间剪开的、没写时间的、竖的、剪得很碎的、折两行的、平台没给视频的、还没下载的、一条里两段的、什么画面都没有的。
// 视频的地址先是一个放不了的（「视频无法播放」）；检查要真放的，用 controls.film 换成能放的那段。
import { picture } from './pictures';
import { categoryOf, slotsIn, theirs, type WireMedium, type WirePrompt } from './promptSamples';

/** 一段：到第几秒、写什么、整理时写的那一句 */
type Beat = readonly [to: number, words: string, line?: string];

interface Sample {
  title: string;
  category: string;
  size: readonly [number, number];
  /** 几段视频，各多长；没给的是平台没给视频（有封面）；空的是连封面都没有 */
  clips?: readonly number[];
  /** 只记了地址，还没下载 */
  away?: boolean;
  /** 前面几句、一段一段、最后几句 */
  first?: string;
  beats?: readonly Beat[];
  last?: string;
  model?: string;
  references?: number;
  seen: number;
}

const SAMPLES: readonly Sample[] = [
  {
    title: '纸船过港', category: '剧情', size: [1280, 720], clips: [30], model: 'Seedance 2.5', seen: 0,
    first: '一只报纸折的小船，在清晨的旧港口漂了三十秒。全片一个镜头跟着它走，水面永远占画面的一半。',
    beats: [
      [4, '贴着水面的低机位，小船从左边漂进来，船头上的铅字还看得清。雾，港口的灯一盏盏在灭。', '小船漂进清晨的旧港'],
      [9, '镜头慢慢升高，露出一排系着缆绳的渔船，木头被水泡得发黑。小船从两条船中间挤过去。', '从两条渔船中间挤过去'],
      [15, '一只猫蹲在[栏杆]上看它，尾巴尖轻轻动了一下。水声盖过远处的汽笛。', '一只猫蹲着看它'],
      [21, '起风了，船身歪了一下，进了一点水。镜头跟着晃，再稳住。', '起风了，船进了水'],
      [26, '一个孩子的手伸进画面，把船扶正，推了一把。只看得见手和蓝色的袖口。', '孩子的手把船扶正'],
      [30, '小船漂出港口，太阳刚好从海平面上来，整张报纸被照得透亮。画面停住。', '日出，小船漂出港口'],
    ],
    last: '全程不要字幕、不要人脸。声音只有水、绳子和远处的汽笛。',
  },
  {
    title: '茶杯里的海', category: '微缩', size: [1280, 720], clips: [15], seen: 1,
    first: 'A storm the size of a teacup. Porcelain cup on a kitchen table at night, single warm lamp. The tea begins to swell, tiny waves climb the ' +
      'rim and fall back. A ship no bigger than a clove rides them out, sails lit from within. The camera never cuts: one slow push from the ' +
      'table edge down to the waterline, then a quarter turn around the cup. Steam becomes low cloud. A spoon leans against the saucer like a ' +
      'fallen bridge. Real liquid, real scale, no cartoon foam. Ends when the lamp flickers once and the sea goes flat.',
  },
  {
    title: '木偶下班', category: '动画', size: [720, 1280], clips: [12], model: 'Kling 3.1', references: 1, seen: 2,
    beats: [
      [3, '木偶戏刚散场，[木偶]自己解开手上的线，一根一根绕好，挂回钩子上。', '木偶自己解开手上的线'],
      [7, '它披上一件人穿的旧外套，袖子长出一大截，推开后台的小门。', '披上旧外套，推开小门'],
      [12, '街上下着小雨，它撑开一把伞，走进下班的人群里，谁也没有回头。', '撑伞走进下班的人群'],
    ],
  },
  {
    title: '一百双手做一碗面', category: '人群拼图', size: [1280, 720], clips: [15], model: 'Seedance 2.5', seen: 3,
    first: 'Fast hands, one bowl. Every cut lands on the beat, every hand belongs to somebody else.',
    beats: ['flour falls', 'an egg breaks', 'dough folds', 'the pin rolls', 'a knife taps', 'noodles fly', 'water boils', 'steam', 'broth pours',
      'one leaf', 'chopsticks', 'the first bite'].map((words, n): Beat => [(n + 1) * 1.25, words, `第 ${n + 1} 双手`]),
    last: 'Overhead, same bowl, same table, light never changes.',
  },
  {
    title: '醒来的那条街', category: '风景', size: [1280, 720], clips: [58], model: 'Veo 4', seen: 4,
    beats: [
      [8, '天还没亮，整条街只有早点铺的灯开着，蒸笼一揭，白气涌出来把招牌都遮住了。', '早点铺揭开蒸笼'],
      [16, '镜头顺着街往前推，卷帘门一扇接一扇升起来，声音由远到近。', '卷帘门一扇扇升起来'],
      [25, '送报的自行车从镜头前面过去，车铃响了两下，后座的报纸散了一张，在地上打转。', '送报的自行车经过'],
      [34, '太阳照到二楼的窗台，一只手把[花盆]往外挪了挪，水滴下来，落在楼下的雨棚上。', '二楼的手挪了挪花盆'],
      [43, '人多起来了，都是背影和脚步，镜头压得很低，跟着一双红色的雨鞋走。', '跟着一双红雨鞋走'],
      [51, '雨鞋停在一家还没开门的唱片店前面，玻璃里映出整条街。', '雨鞋停在唱片店门口'],
      [58, '门从里面打开，音乐放出来，画面一下子亮了。', '门开了，音乐放出来'],
    ],
    last: '一镜到底的感觉，剪接都藏在经过镜头的人和车后面。',
  },
  {
    title: '雪原上的末班车', category: '运镜', size: [1280, 720], model: 'Seedance 2.5', seen: 5,
    beats: [
      [5, 'Wide aerial, a single lit tram crossing an empty snowfield at blue hour, its shadow longer than itself.', '亮着灯的电车穿过雪原'],
      [10, 'The camera drops and matches its speed, frost flowers growing across the window, one passenger asleep.', '车窗结着霜，一个人睡着了'],
      [15, 'The tram stops where there is no stop. The door opens. Snow comes in and nobody gets on.', '停在没有站的地方'],
    ],
  },
  {
    title: '夜市收摊以后', category: '风景', size: [1920, 1080], clips: [10], away: true, seen: 9,
    first: '夜市散了，地上全是水和灯的倒影。镜头贴着地面往前滑，经过叠起来的塑料凳、还在冒烟的炉子、一只叼着鱼尾巴跑过去的猫。' +
      '最后一盏灯是卖糖水的，老板在擦桌子，擦一下，灯影就碎一下。',
  },
  {
    title: '会跳舞的晾衣绳', category: '动作', size: [1280, 720], clips: [6], seen: 10,
    beats: [[3, 'Laundry line at noon, shirts hanging still.', '正午，衬衫一动不动'], [6, 'Wind arrives and the shirts start a perfect chorus line.', '风来了，衬衫跳起舞']],
  },
  {
    title: '手表里住着的人', category: '微缩', size: [1280, 720], clips: [8], model: 'Veo 4', seen: 12,
    first: '打开一只怀表，齿轮之间住着一个很小的钟表匠。他每天的工作是推着秒针走。今天他睡过了头，整座城市的钟慢了一秒。',
  },
  {
    title: '沙漠里的灯塔', category: '灾难', size: [2100, 900], clips: [20], model: 'Kling 3.1', seen: 14,
    beats: [
      [6, '沙丘像海浪一样慢慢移动，远处一座灯塔，灯还亮着。', '沙丘尽头亮着一座灯塔'],
      [13, '沙暴从地平线上立起来，一堵墙那么高，灯塔的光在里面一明一灭。', '沙暴像墙一样立起来'],
      [20, '风停了，沙子落下来，灯塔的门口停着一条船。', '风停了，门口停着一条船'],
    ],
  },
  {
    title: '两个结局的信', category: '剧情', size: [1280, 720], clips: [10, 10], model: 'Seedance 2.5', seen: 17,
    beats: [[4, '一封信从门缝底下推进来，蜡封是[颜色]的。', '信从门缝底下推进来'], [10, '一只手把它捡起来。第一个结局：打开了。第二个结局：又推了回去。', '一只手把它捡起来']],
  },
  {
    title: '海底邮局', category: '动画', size: [1280, 720], seen: 21,
    first: 'An octopus runs a post office on the seabed. Eight arms, eight stamps, one very small counter. Bubbles carry the letters up. ' +
      'Stop-motion clay, visible fingerprints, warm practical lights inside bottles.',
  },
  {
    title: '最后一根火柴', category: '其他', size: [1280, 720], clips: [], seen: 24,
    beats: [[4, '漆黑一片，划火柴的声音。', '黑暗里划着火柴'], [9, '火苗照亮一张很老的地图，边缘开始卷起来。', '火苗照亮一张老地图'], [12, '火快烧到手指，画面回到漆黑。', '火灭了']],
  },
  {
    title: '面包在长大', category: '产品', size: [1080, 1080], clips: [5], seen: 27,
    first: '延时摄影：一团面在玻璃碗里慢慢发起来，表面鼓起、裂开，光从早晨走到中午。五秒，不要人手。',
  },
];

/** 编的视频在哪：检查换成能放的 */
export const DEAD_FILM = 'data:video/webm,';

/** 照后台的分法（PromptFrames.spans）：每截几格，各在第几秒 */
export function frames(seed: number, seconds: number, [width, height]: Sample['size'], beats: readonly Beat[]) {
  const ends = beats.length > 1 ? beats.map(([to]) => to) : [seconds], one = Math.max(5, seconds / 18), wide = ((16 / 9) * height) / width;
  return ends.flatMap((to, k) => {
    const from = ends[k - 1] ?? 0, long = to - from, count = Math.max(1, Math.round(Math.max(long / one, (long / seconds) * 6) * wide));
    const across = Math.round((180 * width) / height);
    return Array.from({ length: count }, (_, n) => ({ at: from + (long * (n + 0.5)) / count, src: picture(seed + k, across, 180 + n) }));
  });
}

/** 前面几句、一段一段、最后几句写成一份，每段开头写着第几秒到第几秒 */
export function written({ first, beats = [], last }: Pick<Sample, 'first' | 'beats' | 'last'>): Pick<WirePrompt, 'text' | 'segments'> {
  const segments: WirePrompt['segments'] = [];
  let text = first ?? '', start = 0;
  for (const [end, words, line] of beats) {
    if (text) text += segments.length ? '\n' : '\n\n';
    const part = `${start}–${end}s：${words}`;
    segments.push({ start, end, at: text.length, length: part.length, ...(line && { line }) });
    text += part;
    start = end;
  }
  return { text: last ? `${text}\n\n${last}` : text, segments };
}

/** 第 n 条（从 0 数，越大越旧） */
export function sampleFilm(n: number, items: readonly { id: number }[], now = Date.now()): WirePrompt {
  const { title, category, size, clips, away, first, beats = [], last, model, references = 0, seen } = SAMPLES[n % SAMPLES.length]!;
  const round = Math.floor(n / SAMPLES.length), [width, height] = size, { text, segments } = written({ first, beats, last });
  const url = (name: string) => `https://example.com/film/${n}/${name}`;
  const poster = (k: number): WireMedium => ({ role: 'cover', url: url(`${k}.jpg`), src: picture(n + k, width, height), width, height });
  const played = (seconds: number, k: number) => (away ? {} : { src: DEAD_FILM, frames: frames(n * 3 + k, seconds, size, beats) });
  const media = clips?.flatMap((seconds, k): WireMedium[] => [
    { role: 'video', url: url(`${k}.mp4`), width, height, seconds, ...played(seconds, k) }, poster(k),
  ]) ?? [poster(0)];
  if (references) media.push({ role: 'reference', url: url('ref.jpg'), src: picture(n + 7, 900, 900), width: 900, height: 900 });
  return {
    ...theirs(n + 2, items), id: 300_000 - n, kind: 'video', category: categoryOf('video', category),
    title: round ? `${title}（${round + 1}）` : title, text, model, references, slots: slotsIn(text), segments, media,
    saved: new Date(now - (seen + round * 60) * 86_400_000 - n * 60_000).toISOString(), starred: n % 9 === 3,
  };
}

/** 每样各来一条 */
export const FILMS = SAMPLES.length;

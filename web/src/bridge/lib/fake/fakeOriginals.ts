// 假外框的一条收藏的原文（GET /v1/knowledge/original）：主题页那四条来源各有一篇，全是编的。
// 查过哪几句照主题页上的说法来，在字里找得到的给出位置；四篇各管一种情形：两句挨着、一句套着一句的；很长、要收起一截的；
// 带表、有一句在原文里找不到的；原文已经删掉的。
import { entryAt } from './fakeLibrary';
import { DIRECTIONS } from './fakeLibraryWords';

interface Said {
  id: string;
  facet: string;
  mark: string;
  why: string;
  text: string;
  unused?: string;
  checked: unknown[];
  supports: {
    claim: string; item: string; entry: string; title: string; on_tree?: boolean;
    quotes: { text: string; now?: string }[]; fault?: string; note?: string;
  }[];
}

export interface OpenTopic {
  id: string;
  name: string;
  facets: { id: string; name: string }[];
  sources: { key: string; title: string; state: string }[];
  claims: Said[];
  related: { topic: { id: string; name: string } }[];
}

const picture = (color: string) => {
  const size = 'width="320" height="240"', paper = `<rect ${size} fill="${color}"/>`;
  const drawn = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 240" ${size}>${paper}</svg>`;
  return `data:image/svg+xml;utf8,${encodeURIComponent(drawn)}`;
};

const SHORT = [
  '酸了先别怪豆子，多半是磨得太粗。\n酸就先磨细一格，别的先别动。一次只拧一格，冲一杯尝一杯，两样一起改你就不知道是谁起的作用。',
  '- 一个人喝买小号，大的反而冲不匀；小号冲满就是 240 毫升\n- 水开了直接冲，别等\n- 我的记录就三行：用了多少、怎么冲的、喝着怎么样',
  '磨度对照放在这里：https://example.org/sample/grind-chart\n〔图 1〕\n〔视频 1〕',
  '#手冲 #咖啡',
];

/** 一段文字稿：说来说去的闲话，凑够要收起来的长 */
const TALK = [
  '先说说我自己是怎么开始的。第一年我什么都试，今天换滤纸，明天换水壶，豆子也一个礼拜换一种，结果就是每一杯都不一样，好喝了不知道为什么好喝，难喝了也不知道错在哪。',
  '后来我给自己定了个规矩，桌上只留一套东西，连着冲一个月。你别嫌闷，这一个月学到的比前面一年都多，因为变的只有你手上那一下。',
  '再说水。家里的水烧开了会有一层白的，那是水里的东西多了，冲出来发闷。我现在用的是超市里最普通的那种桶装水，不用买贵的。',
  '秤也不用买多好的，能称到一克、能计时就够了。要紧的是每次都称，别拿勺子估，勺子一满一浅差出去两三克，喝着就是两回事。',
  '磨豆机倒是值得多花一点。刀片式的那种磨出来有粗有细，细的先苦了，粗的还酸着，两样混在一杯里，你怎么调都不对。',
  '倒水的时候别急，绕着中间慢慢画圈，别往滤纸边上冲。水从边上溜下去，等于没碰到咖啡粉，喝着就是寡淡。',
  '滤杯底下那几个孔，用久了会堵一点，流得一次比一次慢。你要是觉得最近怎么冲都苦，先把滤杯泡一泡、刷一刷，再去动别的。',
  '豆子放在哪也有讲究。别放冰箱里，拿进拿出那点水汽就够它受的。找个不见光的柜子，袋子上那个气孔朝外，封口压紧就行。',
];

/** 一张长表：说到的那只排在后头，前面几行要收起来 */
const CUPS = ([
  ['型号', '冲着怎么样'],
  ['---', '---'],
  ['树脂的那只', '便宜、轻、摔不坏，用了半年里面会黄一层，不影响喝；第一只买它就行，别一上来就买贵的'],
  ['陶瓷的那只', '好看，也重，冬天要先拿热水烫一遍，不然头一下水温掉得厉害，喝着发酸'],
  ['玻璃的那只', '看得见粉怎么鼓起来的，学闷蒸用它最明白，就是怕磕，水槽里碰一下就缺个口'],
  ['不锈钢的那只', '出门带着放心，凉得也快，夏天在外面冲冰的正好；在家用它图不着什么'],
  ['木头座的那只', '底座是木头的，摆着好看，水溅上去要当场擦干，不然过两个月就有一圈黑印子'],
  ['平底的那只', '三个小孔，水要慢慢等，味道倒是匀，手生的人用它不容易失手，就是得多等半分钟'],
  ['大两号的那只', '一次能冲一壶，三四个人喝正好；一个人用它，粉铺得太薄，水一下就漏过去了'],
  ['折起来的那只', '硅胶的，塞包里不占地方，新买来有股味，多煮两回就没了；底下那圈软，手一碰就歪，倒水的时候得扶着'],
  ['带刻度的那只', '杯壁上印着线，不带秤也能估个大概，估出来差个十来毫升'],
  ['纹路深的那只', '纹路深的那只，同样的磨度快了二十秒'],
  ['纹路浅的那只', '慢一点，磨粗一格正好'],
  ['旧的那只', '还能用，换厚一点的滤纸'],
] as const).map((row) => `| ${row.join(' | ')} |`).join('\n');

const LONG = [
  '# 一支视频讲清手冲水温',
  '这一期只讲一件事：水温。苦了就降两度再试，酸了往上加，先动磨度，再动水温。',
  '## 视频文字',
  TALK.slice(0, 4).join('\n'),
  '说回水温。浅烘我都用九十二度往上，低了就是一股生酸。冲到九十六度就发苦了，烧开放半分钟，正好落在中间。',
  TALK.slice(4).join('\n'),
  [...TALK].reverse().join('\n'),
  '器具带一句：小的那只最多 240。滤纸直接用就行，冲水是多此一举。闷半分钟就够。',
  CUPS,
  '```\n水温 92 度\n闷 30 秒，再分三次倒完\n```',
  '最后说一句存放，开封两周就别指望香味了。',
  TALK.join('\n'),
  '## 评论',
  '> 夜里不睡：九十二度我也试过，浅烘的确实不酸了\n> 早班车：那深烘的呢',
];

const TABLE = [
  '# 一张表：多少豆子、多少水、滴多久',
  '自己喝用小号。十五克粉，两百五十克水，两分半到三分钟，照着这个数来，差不了太多。',
  '| 型号 | 一次最多 | 滴完要多久 | 适合谁 |\n| --- | --- | --- | --- |\n| 小号 | 小号 240 毫升封顶 | 两分钟到两分半 | 一个人喝，或者想多试几种豆子的 |\n'
    + '| 中号 | 中号 480 毫升 | 三分钟上下 | 两个人喝 |\n| 大号 | 大号能到 720 | 四分钟，冲冰的要更久 | 三四个人，或者一次冲一壶放着的 |',
  '两分钟就滴完的，磨细一点再来。',
];

const TEXTS: readonly (readonly string[] | null)[] = [SHORT, LONG, TABLE, null];
const MEDIA = [
  [{ kind: 'image', n: 1, thumb: picture('peru') }, { kind: 'video', n: 1, thumb: picture('sienna') }], // 样式例外：假外框编的图片内容
];
const VERDICTS: readonly (readonly [string, string] | null)[] = [
  ['大意可信，水温那句别照搬', '先磨细、一次只动一样，照着做没问题。刚烧开的水直接冲，只有他一个人这么说，深烘的豆子会苦。'],
  ['水温讲得对，少了一个前提', '九十二度往上，只在浅烘的豆子上试过；深烘的要再低一点。'],
  null,
  null,
];

/** 从字里找出这几句原话：在第几段、第几个字到第几个字 */
const places = (blocks: readonly string[] | null, quotes: readonly string[]) =>
  quotes.flatMap((quote) => {
    const block = blocks?.findIndex((one) => one.includes(quote)) ?? -1;
    return block < 0 ? [] : [{ block, from: blocks![block]!.indexOf(quote), to: blocks![block]!.indexOf(quote) + quote.length }];
  });

export function fakeOriginal(key: string, topic: OpenTopic) {
  const at = topic.sources.findIndex((one) => one.key === key), item = topic.sources[at];
  if (!item) return null;
  const blocks = TEXTS[at] ?? null, verdict = VERDICTS[at];
  const notes = topic.claims.flatMap((claim) =>
    claim.supports.filter((one) => one.item === key).map((one) => {
      const quotes = one.quotes.map((quote) => quote.text);
      return {
        claim: claim.id,
        entry: one.entry,
        mark: one.fault ?? claim.mark,
        text: claim.text,
        why: one.note ?? claim.why,
        checked: claim.checked,
        topic: { id: topic.id, name: topic.name },
        facet: topic.facets.find((facet) => facet.id === claim.facet)?.name ?? '',
        ...(claim.unused ? { unused: claim.unused } : {}),
        quotes,
        at: places(blocks, quotes),
      };
    }),
  );
  const other = topic.related[0]?.topic;
  // 头一条里再有一句写进了别的主题：套在另一句里面
  if (at === 0 && other && notes.length) {
    const said = '冲一杯尝一杯';
    notes.push({
      claim: 'sq8n4rt0001', entry: notes[0]!.entry, mark: 'opinion', text: '每冲一杯都尝一口再说', why: '这是他自己的习惯，不分对错', checked: [],
      topic: other, facet: '怎么尝', quotes: [said], at: places(blocks, [said]),
    });
  }
  const first = (note: (typeof notes)[number]) => (note.at[0] ? note.at[0].block * 1e6 + note.at[0].from : Infinity);
  notes.sort((a, b) => first(a) - first(b));
  const own = topic.claims.flatMap((claim) => claim.supports).find((one) => one.item === key);
  return {
    item,
    entries: [
      {
        id: own?.entry ?? 'e0000000001',
        title: own?.title ?? item.title,
        ...(own?.on_tree ? { on_tree: true } : {}),
        summary: '先调磨度，再调水温；一次只动一样',
        ...(verdict ? { verdict: verdict[0], why: verdict[1] } : {}),
      },
      ...(at === 0 ? [{ ...entryAt(DIRECTIONS[1]!, 0), summary: '把每包的烘焙日期和剩多少贴进去，回一张表' }] : []),
    ],
    ...(blocks ? { text: blocks } : {}),
    media: MEDIA[at] ?? [],
    notes,
  };
}

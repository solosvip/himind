// 编的几份报告（助手第 06 张）：一份写全的（先答、表格、一步步、图、没弄清的），一份只凭知识库的，一份写到一半停下的。
// 出处指着编的收藏里真有的那几条，照抄的话在正文里找得到；哪条不在（检查只摆了几条、一条都没有）就不指着它。
import type { WireItem } from '../protocol';
import { topicNamed } from './fakeKnowledgeNames';
import type { WirePrompt } from './promptSamples';

export interface WireFigure {
  key: string;
  text: string;
  film: boolean;
  src?: string;
  poster?: string;
  width?: number;
  height?: number;
}

export interface WireBlock {
  kind: 'heading' | 'text' | 'list' | 'table' | 'figures';
  text?: string;
  ordered?: boolean;
  items?: { text: string; figures?: WireFigure[]; changing?: boolean }[];
  head?: string[];
  rows?: string[][];
  figures?: WireFigure[];
  changing?: boolean;
}

export interface WireSource {
  key: string;
  group: 'knowledge' | 'item' | 'github' | 'prompt';
  kind: 'item' | 'topic' | 'entry' | 'prompt' | 'report';
  title: string;
  note?: string;
  id?: number;
  item?: WireItem;
  gone?: boolean;
}

export interface WireReport {
  id: number;
  title: string;
  asked: string;
  state: 'writing' | 'done' | 'stopped' | 'failed';
  checking?: boolean;
  problem?: string;
  began_at: string;
  edits?: number;
  blocks: WireBlock[];
  sources: WireSource[];
}

export interface SampleAround {
  items: readonly WireItem[];
  prompts: readonly WirePrompt[];
}

const keyOf = (item: WireItem) => `${item.source}/${item.source_id ?? item.id}`;
export const itemSource = (item: WireItem): WireSource => ({
  key: keyOf(item), group: item.source === 'github' ? 'github' : 'item', kind: 'item', title: item.lead.replace(/\s+/g, ' ').slice(0, 40), id: item.id, item,
});

/** 写全的那一份：问的是把录音交给 AI 整理 */
export function fullReport({ items, prompts }: SampleAround): Pick<WireReport, 'title' | 'asked' | 'blocks' | 'sources'> {
  const having = (words: string) => items.find((one) => one.source === 'x' && !one.trashed && one.lead.includes(words));
  const [meeting, podcast, interview, local, stack, cutout] =
    ['会议录音直接拖进去', '播客剪辑我现在全交给', '用户访谈录音', '本地模型越来越香', '一人公司的工具栈', '免费替代付费抠图'].map(having);
  const project = items.find((one) => one.source === 'github' && !one.trashed);
  const prompt = prompts.find((one) => one.kind === 'video' && one.media.some((had) => had.role === 'video' && had.src));
  const said = (item: WireItem | undefined, quote: string) => (item ? `[[${keyOf(item)}|${quote}]]` : '');
  const picture = (item: WireItem | undefined, n: number, text: string): WireFigure[] => {
    const one = item?.media?.[n];
    return item && one?.thumb ? [{ key: keyOf(item), text, film: false, src: one.thumb, width: one.width, height: one.height }] : [];
  };
  const film = prompt?.media.find((had) => had.role === 'video' && had.src), poster = prompt?.media.find((had) => had.role === 'cover')?.src;
  const films: WireFigure[] = prompt && film ? [{ key: `p${prompt.id}`, text: '给片子配的那一段', film: true, src: film.src, ...(poster && { poster }) }] : [];
  const topic = topicNamed('水温多少合适');
  const blocks: WireBlock[] = [
    {
      kind: 'text',
      text: `先看录音拿来做什么。开会要的是纪要，整段拖进去，3 分钟就有${said(meeting, '3 分钟出纪要和待办清单')}；做播客要的是剪好的一期，口癖、停顿都能交给它去${said(podcast, '自动去口癖、去长停顿')}。`,
    },
    { kind: 'heading', text: '三种用法放在一起看' },
    {
      kind: 'table',
      head: ['', '开会', '播客', '访谈'],
      rows: [
        ['拿回来什么', `纪要和待办清单${said(meeting, '3 分钟出纪要和待办清单')}`, `剪好的一期，带章节${said(podcast, '生成章节和 shownotes')}`,
          `按三栏排好的表${said(interview, '按「痛点 / 现有替代 / 愿付价格」三栏整理')}`],
        ['省多少时间', `一小时的录音 3 分钟${said(meeting, '一小时的周会录音')}`, `3 小时缩到 20 分钟${said(podcast, '从 3 小时缩到 20 分钟')}`, `比自己听快 5 倍${said(interview, '比我自己听快 5 倍')}`],
        ['在哪里处理', `全程在自己电脑上${said(meeting, '全程在本地跑，不上传任何东西')}`, '没写到', '没写到'],
      ],
    },
    { kind: 'heading', text: '在自己电脑上处理' },
    {
      kind: 'list',
      ordered: true,
      items: [
        { text: `先看内存，最好 16G 起${said(local, '电脑内存最好 16G 起')}；第一次还要下载几个 G 的模型${said(local, '第一次要下载几个 G')}。` },
        { text: `把录音拖进去，出来以后先对人名和数字${said(meeting, '人名、数字都没错')}。`, figures: picture(stack, 0, '用到的几样工具') },
        { text: `隐私要紧的都放在本地做，断网也能用${said(local, '隐私、免费、断网也能用')}。` },
      ],
    },
    { kind: 'heading', text: '要配画面的时候' },
    { kind: 'text', text: `抠图不用付费，头发丝和玻璃杯都有人试过${said(cutout, '头发丝和玻璃杯都试了')}。` },
    { kind: 'figures', figures: [...films, ...picture(cutout, 0, '抠出来的高跟鞋'), ...picture(cutout, 1, '抠出来的猫')] },
    { kind: 'heading', text: '没弄清的' },
    { kind: 'text', text: '**要花多少钱。**这几条都没有写。**方言认得准不准。**也没有人提到。' },
  ];
  const sources: WireSource[] = [
    { key: topic.id, group: 'knowledge', kind: 'topic', title: topic.name, note: '咖啡 › 冲煮' },
    ...[meeting, podcast, interview, local, stack, cutout].flatMap((one) => (one ? [itemSource(one)] : [])),
    ...(project ? [itemSource(project)] : []),
    ...(prompt ? [{
      key: `p${prompt.id}`, group: 'prompt', kind: 'prompt', title: prompt.title, note: `视频提示词${prompt.model ? ` · ${prompt.model}` : ''}`, id: prompt.id,
    } as const] : []),
  ];
  return { title: '把录音交给 AI 整理，有哪几种做法', asked: '录音怎么交给 AI 整理，我存过的都怎么说', blocks, sources };
}

/** 只凭知识库的那一份，里面有一条收藏已经删了 */
export function shortReport(): Pick<WireReport, 'title' | 'asked' | 'blocks' | 'sources'> {
  const sour = topicNamed('手冲发酸怎么调'), water = topicNamed('水温多少合适');
  return {
    title: '手冲发酸，先改哪一样',
    asked: '手冲发酸先改什么',
    blocks: [
      { kind: 'text', text: `先把粉磨细一格[[${sour.id}]]，还酸再加水温[[${water.id}]]。` },
      { kind: 'list', ordered: false, items: [{ text: `水温到 92 度再试一杯[[${water.id}]]。` }, { text: '豆子太新也会酸，养一周[[x/9901|刚烘好的先放一周]]。' }] },
    ],
    sources: [
      { key: sour.id, group: 'knowledge', kind: 'topic', title: sour.name, note: '咖啡 › 手冲' },
      { key: water.id, group: 'knowledge', kind: 'topic', title: water.name, note: '咖啡 › 冲煮' },
      { key: 'x/9901', group: 'item', kind: 'item', title: '刚烘好的豆子先别喝', gone: true },
    ],
  };
}

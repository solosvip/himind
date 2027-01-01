// 知识树还空着时那一页写什么：左上角三步各到哪了，底下那个框里写现在该做的一件、点了去哪，框下面写会把什么发给谁。只有计算，不碰页面。
import { spaced } from '../../shared';

/** 现在到哪了：都是用的地方问来的 */
export interface FirstFacts {
  /** 收了几条 */
  saved: number;
  /** 助手用的模型发给谁（服务商，或者本机 AI 工具的名字）；没选是 null，没问到是 undefined */
  model: string | null | undefined;
  /** 待归类几项，树上已经有的主干 */
  waiting: number;
  trunks: readonly string[];
  /** 正在照方向拆、正在归的几条收藏（其他 AI 拆进来的、重新拆解的）；整队停住了的原因；没拆成、没归成的几条 */
  splitting: number;
  settling: number;
  paused: string | null;
  failed: number;
}

/** 点了去哪：设置里选模型、设置「知识库」（自动读取）、收藏的列表、待归类、拆解进度 */
export type FirstGo = 'models' | 'directions' | 'items' | 'waiting' | 'progress';

export interface FirstStep {
  name: string;
  /** 名字后面的灰字：做完的写做成了什么，没轮到的写要做什么；正轮到的不写，底下的框里写着 */
  note: string;
  done: boolean;
  go: FirstGo;
}

export interface FirstNext {
  text: string;
  /** 前面那个小圆点：正在做、停住了 */
  state?: 'running' | 'failed';
  button: string;
  go: FirstGo;
}

export interface FirstWords {
  steps: readonly FirstStep[];
  /** 现在是第几步 */
  at: number;
  next: FirstNext;
  /** 会把什么发给谁，一行一样 */
  sends: readonly string[];
}

const PROGRESS = { button: '查看进度', go: 'progress' } as const;

/** 现在该做的一件：停住的、正在做的最先说，再是等用户点头的，再是还没弄好的 */
function nextOf({ saved, model, waiting, splitting, settling, paused, failed }: FirstFacts): [at: number, next: FirstNext] {
  if (paused !== null) return [splitting || !settling ? 1 : 2, { text: paused, state: 'failed', ...PROGRESS }];
  if (splitting) return [1, { text: `正在拆解 ${splitting} 条收藏`, state: 'running', ...PROGRESS }];
  if (settling) return [2, { text: `正在归入知识树 ${settling} 条`, state: 'running', ...PROGRESS }];
  if (waiting) return [2, { text: `${waiting} 项内容等待归类`, button: '前往待归类', go: 'waiting' }];
  if (model === null) return [0, { text: '选择助手使用的模型', button: '前往设置', go: 'models' }];
  if (failed) return [1, { text: `${failed} 条收藏处理失败`, state: 'failed', ...PROGRESS }];
  return [1, { text: saved ? '在任意一条收藏下方点「存到知识库」' : '保存收藏后，在它下方点「存到知识库」', button: '前往收藏', go: 'items' }];
}

export function firstWords(facts: FirstFacts): FirstWords {
  const { model, waiting, trunks } = facts, [at, next] = nextOf(facts), rooted = trunks.length > 0;
  const steps: FirstStep[] = [
    { name: '选择模型', done: typeof model === 'string', note: model ?? '用于助手', go: 'models' },
    { name: '选择收藏', done: false, note: '在收藏下方点「存到知识库」', go: 'items' },
    { name: '确认用途', done: rooted, note: rooted ? trunks.join('、') : waiting ? `${waiting} 项待归类` : '助手先给出建议，确认后写成主题', go: waiting ? 'waiting' : 'items' },
  ];
  return {
    steps: steps.map((step, i) => (i === at && !step.done ? { ...step, note: '' } : step)), at, next,
    sends: [`整理时将这条收藏和相关收藏的文字，以及最近收藏的标题发送给${spaced(model ?? '所选模型')}`],
  };
}

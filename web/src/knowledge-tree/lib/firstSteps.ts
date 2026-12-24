// 知识树还空着时那一页写什么：左上角三步各到哪了，底下那个框里写现在该做的一件、点了去哪，框下面写会把什么发给谁。只有计算，不碰页面。

/** 现在到哪了：都是用的地方问来的 */
export interface FirstFacts {
  /** 收了几条 */
  saved: number;
  /** 拆解、沉淀各发给谁（服务商，或者本机 AI 工具的名字）；没选是 null，没问到是 undefined */
  split: string | null | undefined;
  settle: string | null | undefined;
  /** 沉淀用的那个能上网查证 */
  looksUp: boolean;
  /** 哪个拆解方向的内容会归入知识树（开着的头一个）；一个都没开是 null */
  direction: string | null;
  /** 拆出来几条内容，里头几条是会归入知识树的方向拆的；待归类几项 */
  entries: number;
  fitting: number;
  waiting: number;
  /** 树上已经有的主干 */
  trunks: readonly string[];
  /** 正在拆、正在归的几条收藏；整队停住了的原因；没拆成、没归成的几条 */
  splitting: number;
  settling: number;
  paused: string | null;
  failed: number;
}

/** 点了去哪：设置里选模型、设置里的拆解方向、收藏的列表、待归类、拆解进度 */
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
  /** 会把什么发给谁：拆解一行、沉淀一行 */
  sends: readonly [string, string];
}

const PROGRESS = { button: '查看进度', go: 'progress' } as const;
const MODELS = { button: '前往设置', go: 'models' } as const;
const ITEMS = { button: '前往收藏', go: 'items' } as const;

/** 现在该做的一件：停住的、正在做的最先说，再是等用户点头的，再是还没弄好的 */
function nextOf({ saved, split, settle, direction, entries, fitting, waiting, splitting, settling, paused, failed }: FirstFacts): FirstNext {
  if (paused !== null) return { text: paused, state: 'failed', ...PROGRESS };
  if (splitting) return { text: `正在拆解 ${splitting} 条收藏`, state: 'running', ...PROGRESS };
  if (settling) return { text: `正在归入知识树 ${settling} 条`, state: 'running', ...PROGRESS };
  if (waiting) return { text: `${waiting} 项内容等待归类`, button: '前往待归类', go: 'waiting' };
  if (split === null) return { text: `选择拆解${settle === null ? '和沉淀' : ''}使用的模型`, ...MODELS };
  if (settle === null) return { text: '选择沉淀使用的模型', ...MODELS };
  if (failed) return { text: `${failed} 条收藏处理失败`, state: 'failed', ...PROGRESS };
  if (direction === null) return { text: '没有开启会归入知识树的拆解方向', button: '前往设置', go: 'directions' };
  // 归得进的拆过、树还空着：全撤回了，或者归不上去，不能怪没选中
  if (entries && !fitting) return { text: `拆解时选中「${direction}」，才会归入知识树`, ...ITEMS };
  return { text: saved ? '在任意一条收藏下方点「存到知识库」' : '保存收藏后，在它下方点「存到知识库」', ...ITEMS };
}

/** 能上网的只有它：没选、选了别的都说清楚，不然选完了才发现写出来的都标着「未上网查证」 */
const ONLY = '，仅 Claude Code 能上网查证';

function sendsOf({ split, settle, looksUp }: FirstFacts): [string, string] {
  return [
    `拆解时将标题、正文、文字稿、图片中的文字发送给${spaced(split ?? '所选模型')}`,
    `沉淀时将拆出的内容发送给${spaced(settle ?? '所选模型')}${looksUp ? '，并上网查证' : ONLY}`,
  ];
}

/** 英文名字和前面的中文之间空一格 */
const spaced = (name: string) => (/^[\x21-\x7e]/.test(name) ? ` ${name}` : name);

const STEP_OF: Record<FirstGo, number> = { models: 0, directions: 1, items: 1, waiting: 2, progress: 1 };

export function firstWords(facts: FirstFacts): FirstWords {
  const { split, settle, entries, waiting, trunks, splitting, settling } = facts;
  const next = nextOf(facts);
  // 停住的那一队是在归的，也算走到了第三步
  const at = next.go === 'progress' && !splitting && settling ? 2 : STEP_OF[next.go];
  const names = [split, settle].filter((one) => typeof one === 'string');
  const [chosen, taken, rooted] = [names.length === 2, entries > 0, trunks.length > 0];
  const steps: FirstStep[] = [
    { name: '选择模型', done: chosen, note: chosen ? [...new Set(names)].join('、') : '拆解和沉淀各选一个', go: 'models' },
    { name: '拆解收藏', done: taken, note: taken ? `已拆出 ${entries} 条内容` : '在收藏下方点「存到知识库」', go: 'items' },
    { name: '确认主干', done: rooted, note: rooted ? trunks.join('、') : waiting ? `${waiting} 项待归类` : 'AI 提出，由你确认', go: 'waiting' },
  ];
  return { steps: steps.map((step, i) => (i === at && !step.done ? { ...step, note: '' } : step)), at, next, sends: sendsOf(facts) };
}

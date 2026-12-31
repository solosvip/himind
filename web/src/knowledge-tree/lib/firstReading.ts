// 知识树还空着、又开着「自动读取」时那一页写什么：不用一条条点「存到知识库」，存一条自己读一条，只要选沉淀的模型。
// 三步、框、发给谁的样子和 firstSteps.ts 的一样；没开的照那一份写。
import { spaced } from '../../shared';
import type { FirstNext, FirstStep, FirstWords } from './firstSteps';

/** 自动读到哪了 */
export interface Reading {
  /** 还等着读的、读过的、以前收的还没读的，各几条 */
  left: number;
  read: number;
  older: number;
  /** 停住的原因 */
  stopped: string | null;
}

interface Facts {
  settle: string | null | undefined;
  waiting: number;
  trunks: readonly string[];
  reading: Reading;
}

const SETTINGS = { button: '前往设置', go: 'directions' } as const;

/** 等用户点头的排在正读着的前面：几百条读着，加一根主干马上就有地方放 */
function nextOf({ settle, waiting, reading: { left, older, stopped } }: Facts): [at: number, next: FirstNext] {
  if (settle === null) return [0, { text: '选择沉淀使用的模型', button: '前往设置', go: 'models' }];
  if (stopped !== null) return [1, { text: stopped, state: 'failed', ...SETTINGS }];
  if (waiting) return [2, { text: `${waiting} 项内容等待归类`, button: '前往待归类', go: 'waiting' }];
  if (left) return [1, { text: `正在读取 ${left} 条收藏`, state: 'running', ...SETTINGS }];
  if (older) return [1, { text: '新存的会自动读取，以前的在设置中选择', ...SETTINGS }];
  return [1, { text: '新存的收藏会自动读进知识树', button: '前往收藏', go: 'items' }];
}

export function readingWords(facts: Facts): FirstWords {
  const { settle, waiting, trunks, reading } = facts, [at, next] = nextOf(facts), chosen = typeof settle === 'string', rooted = trunks.length > 0;
  const steps: FirstStep[] = [
    { name: '选择模型', done: chosen, note: chosen ? settle : '用于读取收藏', go: 'models' },
    { name: '读取收藏', done: reading.read > 0, note: reading.read ? `已读取 ${reading.read} 条` : '保存后自动读取', go: 'directions' },
    { name: '确认主干', done: rooted, note: rooted ? trunks.join('、') : waiting ? `${waiting} 项待归类` : 'AI 提出，由你确认', go: 'waiting' },
  ];
  return {
    steps: steps.map((step, i) => (i === at && !step.done ? { ...step, note: '' } : step)), at, next,
    sends: [`读取时将标题、正文、文字稿、图片中的文字，和知识树中相近的内容发送给${spaced(settle ?? '所选模型')}`],
  };
}

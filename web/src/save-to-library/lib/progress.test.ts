import { describe, expect, it } from 'vitest';
import type { ExtractJob } from '../../bridge';
import { announcement, batchSaid, justFinished, listing, needsSettings, resultLines, settingsFor, stateLine, summary } from './progress';

const job = (over: Partial<ExtractJob> = {}): ExtractJob => ({
  id: 'j1', key: 'x/1', title: '手冲咖啡怎么冲', directions: ['d1'], state: 'splitting', at: '2026-12-20T02:28:00Z', ahead: 0,
  doing: null, waits: null, until: null, why: null, made: [], nothing: [], missed: [], dropped: [], unseen: 0, unheard: 0, grew: [], waiting: null,
  ...over,
});
const names = (id: string) => ({ d1: '知识点', d2: '提示词' })[id] ?? id;

describe('侧栏那一行数什么', () => {
  it('正在做的、整队停住的、没看过的失败分开数', () => {
    const jobs = [job(), job({ id: 'j2', state: 'queued' }), job({ id: 'j3', state: 'queued', why: '密钥不对' }), job({ id: 'j4', state: 'failed', why: '读不懂' })];
    expect(summary(jobs, new Set())).toMatchObject({ running: 2, paused: '密钥不对', failed: [{ id: 'j4' }] });
    expect(summary(jobs, new Set(['j4'])).failed).toEqual([]);
  });
});

describe('进度窗口照什么先后列', () => {
  const many = (from: number, count: number, over: Partial<ExtractJob>) => Array.from({ length: count }, (_, n) => job({ id: `j${from + n}`, ...over }));
  const ids = (jobs: readonly ExtractJob[]) => listing(jobs).shown.map((one) => one.id);

  it('正在做的、没拆成的、做完的；排着的不一条条列（防：没拆成的排在三十件后面看不见）', () => {
    const jobs = [job({ id: 'now' }), ...many(0, 30, { state: 'queued' }), ...many(40, 26, { state: 'done' }), ...many(90, 2, { state: 'failed' })];
    expect(ids(jobs).slice(0, 4)).toEqual(['now', 'j90', 'j91', 'j40']);
    expect(ids(jobs)).toHaveLength(20);
    expect(listing(jobs).queued).toBe(30);
  });

  it('没拆成的超过二十件也全列', () => {
    expect(ids([...many(0, 25, { state: 'failed' }), ...many(40, 3, { state: 'done' })])).toHaveLength(25);
  });

  it('没有在做的时候排头那一件单独列：刚开始、模型忙、整队停住都看得见为什么', () => {
    const stuck = many(0, 3, { state: 'queued', why: '余额不足' });
    expect(ids(stuck)).toEqual(['j0']);
    expect(listing(stuck).queued).toBe(2);
    expect(listing([job({ state: 'queued', waits: '模型繁忙' })])).toMatchObject({ shown: [{ id: 'j1' }], queued: 0 });
  });
});

describe('开不了始时要不要「前往设置」', () => {
  it('没选模型、密钥、余额要去；收藏本身没内容的不去', () => {
    expect(needsSettings('未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择')).toBe(true);
    expect(needsSettings('读不出所选模型的密钥')).toBe(true);
    expect(needsSettings('所选模型的账户余额不足')).toBe(true);
    expect(needsSettings('这条收藏目前只有链接，还没有内容')).toBe(false);
  });
});

describe('一批全做完了说一句', () => {
  const grew = (id: string) => [{ topic: { id, name: id }, did: '' }];

  it('几条拆完、补充到几个主题、几条没成；主题只算不重的', () => {
    const jobs = [job({ state: 'done', grew: grew('n1') }), job({ state: 'done', grew: grew('n1') }), job({ state: 'done', grew: grew('n2') })];
    expect(batchSaid(jobs)).toEqual({ text: '已拆解 3 条，补充到 2 个主题', topic: null, failed: false });
    expect(batchSaid([job({ state: 'done', grew: grew('n1') }), job({ state: 'done' })])).toMatchObject({ topic: 'n1' });
    expect(batchSaid([job({ state: 'done' }), job({ state: 'failed' })])).toEqual({ text: '已拆解 1 条，1 条拆解失败', topic: null, failed: true });
  });

  it('全是自己停下的：不说', () => {
    expect(batchSaid([job({ state: 'canceled' }), job({ state: 'canceled' })])).toBeNull();
  });
});

describe('这一件现在说什么', () => {
  it('排着、在认图、在拆哪个方向、在等、停住、拆好、没拆成', () => {
    expect(stateLine(job({ state: 'queued', ahead: 2 }), names)).toBe('排队中，前面 2 条');
    expect(stateLine(job({ state: 'reading' }), names)).toBe('正在识别图片中的文字');
    expect(stateLine(job({ doing: 'd2' }), names)).toBe('正在拆解：提示词');
    expect(stateLine(job({ waits: '模型繁忙，稍后自动继续' }), names)).toBe('模型繁忙，稍后自动继续');
    expect(stateLine(job({ state: 'queued', why: '余额不足' }), names)).toBe('已暂停：余额不足');
    expect(stateLine(job({ state: 'done', made: [{ direction: 'd1', entries: 3 }, { direction: 'd2', entries: 2 }] }), names))
      .toBe('已拆出 5 条：知识点 3 条、提示词 2 条');
    expect(stateLine(job({ state: 'done' }), names)).toBe('没有可拆出的内容');
    expect(stateLine(job({ state: 'failed', why: '密钥不对' }), names)).toBe('拆解失败：密钥不对');
    expect(stateLine(job({ state: 'canceled', why: '收藏已移到最近删除' }), names)).toBe('已停止：收藏已移到最近删除');
  });

  it('下面几行：长进哪个主题、几句待归类排在前面（点得过去），没有可拆的、没看到的图和视频跟在后面', () => {
    const done = job({
      state: 'done', made: [{ direction: 'd1', entries: 3 }], nothing: [{ direction: 'd2', why: '没有提示词' }], waiting: 2, unseen: 1,
      grew: [{ topic: { id: 'n1', name: '手冲发酸怎么调' }, did: '补了一段水温' }],
    });
    expect(resultLines(done, names)).toEqual([
      { kind: 'topic', id: 'n1', name: '手冲发酸怎么调', did: '补了一段水温' },
      { kind: 'waiting', count: 2 },
      { kind: 'note', text: '提示词没有可拆出的内容：没有提示词' },
      { kind: 'note', text: '1 张图片不在这台电脑上，图中文字未识别' },
    ]);
  });

  it('没做完就没拆成的：已经拆出来的那几个方向照写', () => {
    const failed = job({ state: 'failed', why: '回复太长', made: [{ direction: 'd1', entries: 3 }] });
    expect(resultLines(failed, names)).toEqual([{ kind: 'note', text: '知识点 3 条' }]);
  });

  it('整件没拆成、几个方向原因一样：上面那一行说过了，不一个方向再说一遍；原因不一样的照写', () => {
    const same = { direction: 'd1', why: '无法识别 AI 的回复', heard: true };
    const other = { direction: 'd2', why: '回复太长', heard: false };
    const failed = job({ state: 'failed', why: same.why, missed: [same, other] });
    expect(resultLines(failed, names)).toEqual([{ kind: 'note', text: '提示词拆解失败：回复太长' }]);
  });
});

describe('整队停住时去设置哪一页', () => {
  it('后台会说的那几句：没选模型、余额不足去「AI 功能」，密钥、地址不对的去「模型」', () => {
    expect(settingsFor('未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择')).toBe('AI 功能');
    expect(settingsFor('所选模型的账户余额不足')).toBe('AI 功能');
    expect(settingsFor('读不出所选模型的密钥')).toBe('AI 功能');
    expect(settingsFor('所选模型的密钥不对或没有权限，请到设置的「模型」里检查')).toBe('模型');
    expect(settingsFor('所选模型的接口地址或模型名不对，请到设置的「模型」里检查')).toBe('模型');
  });
});

describe('做完说一声', () => {
  it('只说刚做完、刚失败的；开窗口时已经做完的不说（防：一打开就弹一串旧的）', () => {
    const before = new Map([['j1', 'splitting' as const], ['j2', 'done' as const]]);
    const now = [job({ state: 'done' }), job({ id: 'j2', state: 'done' }), job({ id: 'j3', state: 'done' })];
    expect(justFinished(before, now).map((one) => one.id)).toEqual(['j1']);
  });

  it('长进一个主题说主题名、能点过去；长进几个说几个；没沉淀的说拆出几条；失败说失败', () => {
    const grew = [{ topic: { id: 'n1', name: '手冲发酸怎么调' }, did: '' }];
    expect(announcement(job({ state: 'done', grew }))).toEqual({ text: '已补充到「手冲发酸怎么调」', topic: 'n1' });
    expect(announcement(job({ state: 'done', grew: [...grew, ...grew] })).text).toBe('已补充到 2 个主题');
    expect(announcement(job({ state: 'done', made: [{ direction: 'd1', entries: 2 }] })).text).toBe('「手冲咖啡怎么冲」已拆出 2 条');
    expect(announcement(job({ state: 'failed' })).text).toBe('「手冲咖啡怎么冲」拆解失败');
  });
});

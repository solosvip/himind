import { describe, expect, it } from 'vitest';
import type { ExtractJob } from '../../bridge';
import { announcement, batchSaid, justFinished, listing, needsSettings, restText, resultLines, settingsFor, stateLine, summary } from './progress';

const job = (over: Partial<ExtractJob> = {}): ExtractJob => ({
  id: 'j1', key: 'x/1', title: '手冲咖啡怎么冲', directions: ['d1'], state: 'splitting', at: '2026-12-20T02:28:00Z', ahead: 0,
  doing: null, waits: null, until: null, why: null, made: [], nothing: [], missed: [], dropped: [], unseen: 0, unheard: 0, grew: [], waiting: null,
  unplaced: null,
  ...over,
});
const names = (id: string) => ({ d1: '说法', d2: '提示词' })[id] ?? id;
/** 一个方向拆出了几份；拆成一句句说法的那个另有几句 */
const made = (direction: string, entries: number, says: number | null = null) => ({ direction, entries, says });

describe('侧栏那一行数什么', () => {
  it('正在做的、整队停住的、没看过的失败分开数', () => {
    const jobs = [job(), job({ id: 'j2', state: 'queued' }), job({ id: 'j3', state: 'queued', why: '密钥不对' }), job({ id: 'j4', state: 'failed', why: '读不懂' })];
    expect(summary(jobs, new Set())).toMatchObject({ splitting: 2, settling: 0, paused: { id: 'j3' }, failed: [{ id: 'j4' }] });
    expect(summary(jobs, new Set(['j4'])).failed).toEqual([]);
  });

  it('归入知识树的另数；归的那一头停住了也认得出。没归成、自己还会再来的不红，等用户点重试的才红，看过了就不红', () => {
    const until = '2026-12-20T03:20:00Z';
    const jobs = [
      job({ state: 'settling' }), job({ id: 'j2', state: 'settling', waits: '等待归入知识树' }), job({ id: 'j3', state: 'settling', why: '余额不足' }),
      job({ id: 'j4', state: 'done', unplaced: { entries: 1, why: '', until } }),
      job({ id: 'j5', state: 'done', unplaced: { entries: 1, why: '', until: null } }),
    ];
    expect(summary(jobs, new Set())).toMatchObject({ splitting: 0, settling: 2, paused: { id: 'j3', state: 'settling' }, unplaced: [{ id: 'j5' }] });
    expect(summary(jobs, new Set(['j5'])).unplaced).toEqual([]);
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

  it('拆和归各排各的队：拆着的时候，归的那一头没动，排头一件也写着为什么（防：归停住了，窗口里只看见拆得好好的）', () => {
    const jobs = [job({ id: 'now' }), ...many(0, 2, { state: 'queued' }), ...many(10, 3, { state: 'settling', waits: '等待归入知识树' })];
    expect(ids(jobs)).toEqual(['now', 'j10']);
    expect(listing(jobs)).toMatchObject({ queued: 2, settling: 2 });
    expect(ids([job({ id: 'now', state: 'settling' }), ...many(0, 2, { state: 'queued' }), ...many(10, 3, { state: 'settling', waits: '等待归入知识树' })]))
      .toEqual(['now', 'j0']);
  });

  it('没轮到的收成一行：只有一样的只说一样，都轮到了不说', () => {
    expect(restText({ queued: 27, settling: 0 })).toBe('还有 27 条在排队');
    expect(restText({ queued: 0, settling: 2 })).toBe('还有 2 条等待归入知识树');
    expect(restText({ queued: 27, settling: 2 })).toBe('还有 27 条在排队，2 条等待归入知识树');
    expect(restText({ queued: 0, settling: 0 })).toBe('');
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

  it('有没归入知识树的也说，点「查看」去进度窗口（防：只说补充到了哪个主题，剩下的没人知道）', () => {
    const left = job({ state: 'done', unplaced: { entries: 2, why: '', until: null } });
    expect(batchSaid([job({ state: 'done', grew: grew('n1') }), left]))
      .toEqual({ text: '已拆解 2 条，补充到 1 个主题，1 条未能归入知识树', topic: null, failed: true });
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
    expect(stateLine(job({ doing: 'd1' }), names)).toBe('正在拆解：说法');
    expect(stateLine(job({ state: 'done', made: [made('d1', 3, 17), made('d2', 2)] }), names)).toBe('已拆出 17 句说法、提示词 2 条');
    expect(stateLine(job({ state: 'done' }), names)).toBe('没有可拆出的内容');
    expect(stateLine(job({ state: 'failed', why: '密钥不对' }), names)).toBe('拆解失败：密钥不对');
    expect(stateLine(job({ state: 'canceled', why: '收藏已移到最近删除' }), names)).toBe('已停止：收藏已移到最近删除');
  });

  it('说法照句数；以前拆的没记几句，只说拆出了说法；一句都没收下的不写（防：旧的写成「0 句说法」）', () => {
    const done = (...of: ExtractJob['made']) => stateLine(job({ state: 'done', made: of }), names);
    expect(done(made('d1', 1))).toBe('已拆出说法');
    expect(done(made('d1', 1), made('d2', 2))).toBe('已拆出说法、提示词 2 条');
    expect(done(made('d1', 1, 0), made('d2', 2))).toBe('已拆出提示词 2 条');
    expect(done(made('d1', 1, 0))).toBe('没有可拆出的内容');
  });

  it('拆完以后：在归、没轮到、停住；几点接着做，不是今天的带上哪天（防：隔一天才再来的只写 02:20，当成今天）', () => {
    expect(stateLine(job({ state: 'settling' }), names)).toBe('正在归入知识树');
    expect(stateLine(job({ state: 'settling', waits: '已归入知识树，等待更新正文' }), names)).toBe('已归入知识树，等待更新正文');
    expect(stateLine(job({ state: 'settling', why: '余额不足' }), names)).toBe('已暂停：余额不足');
    const today = new Date(new Date().setHours(15, 20, 0, 0)), other = new Date(new Date().getFullYear() - 1, 2, 5, 8, 5);
    expect(stateLine(job({ state: 'settling', waits: '模型繁忙', until: today.toISOString() }), names)).toBe('模型繁忙（15:20）');
    const next = new Date(new Date(today).setDate(today.getDate() + 1)).toISOString();
    expect(stateLine(job({ why: '余额不足', state: 'queued', until: next }), names)).toBe('已暂停：余额不足（明天 15:20 自动重试）');
    for (const state of ['queued', 'settling'] as const) {
      expect(stateLine(job({ state, why: '余额不足', until: today.toISOString() }), names)).toBe('已暂停：余额不足（15:20 自动重试）');
    }
    expect(stateLine(job({ state: 'settling', waits: '模型繁忙', until: other.toISOString() }), names)).toBe(`模型繁忙（${other.getFullYear()}年3月5日 8:05）`);
  });

  it('下面几行：长进哪个主题、几句待归类排在前面（点得过去），没有可拆的、没看到的图和视频跟在后面', () => {
    const done = job({
      state: 'done', made: [made('d1', 3, 9)], nothing: [{ direction: 'd2', why: '没有提示词' }], waiting: 2, unseen: 1,
      grew: [{ topic: { id: 'n1', name: '手冲发酸怎么调' }, did: '补了一段水温' }],
    });
    expect(resultLines(done, names)).toEqual([
      { kind: 'topic', id: 'n1', name: '手冲发酸怎么调', did: '补了一段水温' },
      { kind: 'waiting', count: 2 },
      { kind: 'note', text: '提示词没有可拆出的内容：没有提示词' },
      { kind: 'note', text: '1 张图片不在这台电脑上，图中文字未识别' },
    ]);
    expect(resultLines(job({ state: 'done', nothing: [{ direction: 'd1', why: '只是打招呼' }] }), names)).toEqual([{ kind: 'note', text: '没有可拆出的说法：只是打招呼' }]);
  });

  it('没归入知识树的写几条、为什么、自己几点再来；不会自己再来的不写', () => {
    const until = new Date(new Date().setHours(15, 20, 0, 0)).toISOString(), why = '无法识别 AI 的回复';
    const left = (over: Partial<ExtractJob>) => resultLines(job({ state: 'done', made: [made('d1', 3, 9)], ...over }), names);
    expect(left({ unplaced: { entries: 2, why, until } })).toEqual([{ kind: 'note', text: `有 2 条未能归入知识树：${why}（15:20 自动重试）` }]);
    expect(left({ unplaced: { entries: 2, why, until: null } })).toEqual([{ kind: 'note', text: `有 2 条未能归入知识树：${why}`, error: true }]);
  });

  it('拆完在归的：先说拆出多少，再说归到哪了（防：拆出多少掉在最底下，像另一件事）', () => {
    const grew = [{ topic: { id: 'n1', name: '滤杯怎么挑' }, did: '增加来源' }];
    const settling = job({ state: 'settling', made: [made('d1', 1, 14)], waiting: 2, grew });
    expect(resultLines(settling, names).map((line) => (line.kind === 'note' ? line.text : line.kind))).toEqual(['已拆出 14 句说法', 'topic', 'waiting']);
  });

  it('没做完就没拆成的：已经拆出来的那几个方向照写', () => {
    const failed = job({ state: 'failed', why: '回复太长', made: [made('d1', 1, 9), made('d2', 3)] });
    expect(resultLines(failed, names)).toEqual([{ kind: 'note', text: '9 句说法' }, { kind: 'note', text: '提示词 3 条' }]);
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
    expect(settingsFor('所选模型的密钥不对，请到设置的「模型」里检查')).toBe('模型');
    expect(settingsFor('所选模型的接口地址或模型名不对，请到设置的「模型」里检查')).toBe('模型');
  });
});

describe('做完说一声', () => {
  it('只说刚做完、刚失败的；开窗口时已经做完的不说（防：一打开就弹一串旧的）', () => {
    const before = new Map([['j1', 'splitting' as const], ['j2', 'done' as const]]);
    const now = [job({ state: 'done' }), job({ id: 'j2', state: 'done' }), job({ id: 'j3', state: 'done' })];
    expect(justFinished(before, now).map((one) => one.id)).toEqual(['j1']);
  });

  it('长进一个主题说主题名、能点过去；长进几个说几个；没沉淀的说拆出多少；失败说失败', () => {
    const grew = [{ topic: { id: 'n1', name: '手冲发酸怎么调' }, did: '' }];
    expect(announcement(job({ state: 'done', grew }))).toEqual({ text: '已补充到「手冲发酸怎么调」', topic: 'n1', failed: false });
    expect(announcement(job({ state: 'done', grew: [...grew, ...grew] })).text).toBe('已补充到 2 个主题');
    expect(announcement(job({ state: 'done', made: [made('d2', 2)] })).text).toBe('「手冲咖啡怎么冲」已拆出 2 条');
    expect(announcement(job({ state: 'done', made: [made('d1', 1, 9), made('d2', 2), made('d3', 1)] })).text).toBe('「手冲咖啡怎么冲」已拆出 9 句说法、3 条其他内容');
    expect(announcement(job({ state: 'failed' })).text).toBe('「手冲咖啡怎么冲」拆解失败');
    expect(announcement(job({ state: 'done', grew, unplaced: { entries: 1, why: '', until: null } })))
      .toEqual({ text: '「手冲咖啡怎么冲」有 1 条未能归入知识树', topic: null, failed: true });
  });

  it('名字长的截短（防：推文没有标题，名字是正文开头，一行全被它占满，看不到拆出了几条）', () => {
    const title = '阳台上的薄荷养了两年，把几条管用的记在这里，省得每次都去翻';
    expect(announcement(job({ title, state: 'done', made: [made('d2', 2)] })).text).toBe('「阳台上的薄荷养了两年，把…」已拆出 2 条');
  });
});

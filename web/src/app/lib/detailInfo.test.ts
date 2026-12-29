import { describe, expect, it, vi } from 'vitest';
import type { Category, Grown, Item } from '../../bridge';
import { detailInfo, type DetailInfoActions } from './detailInfo';

const item = (over: Partial<Item> = {}) => ({ id: 7, source: 'wechat', media: [], categories: [], ...over }) as Item;
const cat = (id: number, name: string) => ({ id, name }) as Category;
/** 拆出了几份、总评、写进了哪几个主题各几句 */
const grown = (entries: number, verdict: string | null = null, topics: Record<string, number> = {}): Grown => ({
  verdict,
  entries: Array.from({ length: entries }, (_, i) => ({ id: `e${i}`, title: `第 ${i} 份`, direction: { id: 'd1', name: '知识点', icon: 'quote', onTree: true } })),
  none: [],
  topics: Object.entries(topics).map(([id, claims]) => ({ id, name: `主题 ${id}`, claims })),
  waiting: 0,
  says: [],
});
const actions = (over: Partial<DetailInfoActions> = {}): DetailInfoActions => ({
  categories: { all: [cat(1, '生图提示词'), cat(2, '写作方法'), cat(3, '一人公司')] },
  grown: undefined,
  openCategory: vi.fn(),
  filing: { pick: vi.fn(), file: vi.fn(), confirm: vi.fn(), refuse: vi.fn(), why: { pick: vi.fn(), remove: vi.fn() } },
  reasons: { reasons: [{ id: 5, name: '好工具', items: 2 }, { id: 4, name: '好看', items: 1 }], filling: true, toAgree: null },
  onCopy: vi.fn(),
  onReveal: vi.fn(),
  onKb: vi.fn(),
  onVerdict: vi.fn(),
  onGrown: vi.fn(),
  ...over,
});

describe('详情最底下我记的那一条', () => {
  it('分类一行只列这一条在的，照侧栏的顺序（防：列出全部分类，或者顺序跟着放进去的先后乱跳）', () => {
    const info = detailInfo(item({ categories: [3, 1] }), actions());
    expect(info.categories.map((one) => one.name)).toEqual(['生图提示词', '一人公司']);
    expect(detailInfo(item({ categories: [3] }), actions({ categories: { all: null } })).categories).toEqual([]);
  });

  it('哪几个是 AI 放的照后台写的（防：用户自己放的也带上小标记）', () => {
    expect(detailInfo(item({ categories: [3, 1], aiCategories: [3] }), actions()).byAI).toEqual([3]);
    expect(detailInfo(item({ categories: [3, 1] }), actions()).byAI).toEqual([]);
  });

  it('「可能是」照把握大的在前；点了是放进去、× 是说不是；在分类里了、分类删掉了的不写（防：照侧栏的顺序排，把握小的跑到前面）', () => {
    const shown = item({ categories: [], maybeCategories: [3, 99, 1] });
    const run = actions();
    const info = detailInfo(shown, run);
    expect(info.maybe.map((one) => one.name)).toEqual(['一人公司', '生图提示词']);
    info.accept(3);
    expect(run.filing.file).toHaveBeenLastCalledWith([shown], 3, true);
    info.refuse(info.maybe[1]!);
    expect(run.filing.refuse).toHaveBeenCalledWith(shown, info.maybe[1]);
    expect(detailInfo(item({ categories: [2], maybeCategories: [3] }), run).maybe).toEqual([]);
    expect(detailInfo(item({ categories: [] }), run).maybe).toEqual([]);
  });

  it('「为什么收」照原因表的顺序，加、去掉都是对着这一条的；原因表还没要到时空着（防：照记上的先后乱跳，或者读不到就整块不出来）', () => {
    const shown = item({ id: 42, reasons: [4, 5, 99] });
    const run = actions();
    const info = detailInfo(shown, run);
    expect(info.reasons.map((one) => one.name)).toEqual(['好工具', '好看']);
    info.removeReason(info.reasons[0]!);
    expect(run.filing.why.remove).toHaveBeenCalledWith(shown, info.reasons[0]);
    const button = {} as HTMLElement;
    info.addReason(button);
    expect(run.filing.why.pick).toHaveBeenCalledWith(shown, button);
    expect(detailInfo(shown, actions({ reasons: null })).reasons).toEqual([]);
  });

  it('移出、放进、复制路径都是对着这一条的（防：所有来源共用一份后，点了动到别的那条）', () => {
    const shown = item({ id: 42 });
    const run = actions();
    const info = detailInfo(shown, run);
    const button = {} as HTMLElement;
    info.removeFrom(2);
    info.addTo(button);
    info.copy();
    expect(run.filing.file).toHaveBeenLastCalledWith([shown], 2, false);
    info.confirm(1);
    expect(run.filing.confirm).toHaveBeenCalledWith(shown, 1);
    expect(run.filing.pick).toHaveBeenCalledWith([shown], button);
    expect(run.onCopy).toHaveBeenCalledWith(shown);
  });

  it('知识库那颗：没拆过的开「存到知识库」；拆过的写着拆出多少，点了看拆出了什么（防：拆过的和没拆过的一个样，拆出的说法没处看）', () => {
    const [onKb, onGrown, button, shown] = [vi.fn(), vi.fn(), {} as HTMLElement, item()];
    const fresh = detailInfo(shown, actions({ onKb, onGrown }));
    expect(fresh.kb.got).toBe('');
    fresh.kb.open(button);
    expect(onKb).toHaveBeenCalledWith(shown);
    expect(onGrown).not.toHaveBeenCalled();
    const says = ['c1', 'c2'].map((id) => ({ id, text: id, state: 'settled' as const, topic: 'n1', mark: null, waiting: null, why: null }));
    const known = grown(2, null, { n1: 2 }), prompt = { ...known.entries[1]!, direction: { id: 'd2', name: '提示词', icon: 'sparkles', onTree: false } };
    const split = detailInfo(shown, actions({ onKb, onGrown, grown: { ...known, entries: [known.entries[0]!, prompt], says } }));
    expect(split.kb.got).toBe('2 句说法、1 条其他内容');
    split.kb.open(button);
    expect(onGrown).toHaveBeenCalledWith(shown, button);
    expect(onKb).toHaveBeenCalledTimes(1);
  });

  it('「查证」写总评，点了去看它的原文，从它写进去最多的那个主题看；一样多的算先写进去的那个（防：写进好几个主题的，左边列的是不相干的那个）', () => {
    const onVerdict = vi.fn();
    const shown = item();
    const open = (topics: Record<string, number>) => {
      const { verdict } = detailInfo(shown, actions({ onVerdict, grown: grown(2, '大意可信，一处别照做', topics) }));
      expect(verdict?.text).toBe('大意可信，一处别照做');
      verdict!.open();
    };
    open({ n1: 1, n2: 4, n3: 4 });
    expect(onVerdict).toHaveBeenLastCalledWith(shown, 'n2');
    open({});
    expect(onVerdict).toHaveBeenLastCalledWith(shown, undefined);
  });

  it('没拆过、拆过还没查证的，不写「查证」（防：底下空着一颗胶囊）', () => {
    expect(detailInfo(item(), actions()).verdict).toBeNull();
    expect(detailInfo(item(), actions({ grown: grown(1) })).verdict).toBeNull();
  });

  it('底下那一条的「在访达中显示」显示的是这一条（公众号这条线第 21 张；防：点了显示的是上一条、别的条）', () => {
    const onReveal = vi.fn();
    detailInfo(item({ id: 9 }), actions({ onReveal })).reveal();
    expect(onReveal).toHaveBeenCalledWith(expect.objectContaining({ id: 9 }));
  });
});

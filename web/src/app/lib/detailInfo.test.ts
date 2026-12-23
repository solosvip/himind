import { describe, expect, it, vi } from 'vitest';
import type { Category, Item, Kb } from '../../bridge';
import { detailInfo, type DetailInfoActions } from './detailInfo';

const item = (over: Partial<Item> = {}) => ({ id: 7, source: 'wechat', media: [], categories: [], ...over }) as Item;
const cat = (id: number, name: string) => ({ id, name }) as Category;
const actions = (over: Partial<DetailInfoActions> = {}): DetailInfoActions => ({
  categories: { list: [cat(1, '生图提示词'), cat(2, '写作方法'), cat(3, '一人公司')] },
  kb: null,
  openCategory: vi.fn(),
  filing: { pick: vi.fn(), file: vi.fn(), confirm: vi.fn(), refuse: vi.fn(), why: { pick: vi.fn(), remove: vi.fn() } },
  reasons: { reasons: [{ id: 5, name: '好工具', items: 2 }, { id: 4, name: '好看', items: 1 }], filling: true, toAgree: null },
  onCopy: vi.fn(),
  onReveal: vi.fn(),
  onRetry: vi.fn(),
  originalLost: false,
  ...over,
});

describe('详情下面那一块 himind 信息', () => {
  it('分类一行只列这一条在的，照侧栏的顺序（防：列出全部分类，或者顺序跟着放进去的先后乱跳）', () => {
    const info = detailInfo(item({ categories: [3, 1] }), actions());
    expect(info.bar.categories.map((one) => one.name)).toEqual(['生图提示词', '一人公司']);
    expect(detailInfo(item({ categories: [3] }), actions({ categories: { list: null } })).bar.categories).toEqual([]);
  });

  it('哪几个是 AI 放的照后台写的（防：用户自己放的也带上小标记）', () => {
    expect(detailInfo(item({ categories: [3, 1], aiCategories: [3] }), actions()).bar.byAI).toEqual([3]);
    expect(detailInfo(item({ categories: [3, 1] }), actions()).bar.byAI).toEqual([]);
  });

  it('「可能是」照把握大的在前；点了是放进去、× 是说不是；在分类里了、分类删掉了的不写（防：照侧栏的顺序排，把握小的跑到前面）', () => {
    const shown = item({ categories: [], maybeCategories: [3, 99, 1] });
    const run = actions();
    const info = detailInfo(shown, run);
    expect(info.bar.maybe.map((one) => one.name)).toEqual(['一人公司', '生图提示词']);
    info.bar.accept(3);
    expect(run.filing.file).toHaveBeenLastCalledWith([shown], 3, true);
    info.bar.refuse(info.bar.maybe[1]!);
    expect(run.filing.refuse).toHaveBeenCalledWith(shown, info.bar.maybe[1]);
    expect(detailInfo(item({ categories: [2], maybeCategories: [3] }), run).bar.maybe).toEqual([]);
    expect(detailInfo(item({ categories: [] }), run).bar.maybe).toEqual([]);
  });

  it('「为什么收」照原因表的顺序，加、去掉都是对着这一条的；原因表还没要到时空着（防：照记上的先后乱跳，或者读不到就整块不出来）', () => {
    const shown = item({ id: 42, reasons: [4, 5, 99] });
    const run = actions();
    const info = detailInfo(shown, run);
    expect(info.bar.reasons.map((one) => one.name)).toEqual(['好工具', '好看']);
    info.bar.removeReason(info.bar.reasons[0]!);
    expect(run.filing.why.remove).toHaveBeenCalledWith(shown, info.bar.reasons[0]);
    const button = {} as HTMLElement;
    info.bar.addReason(button);
    expect(run.filing.why.pick).toHaveBeenCalledWith(shown, button);
    expect(detailInfo(shown, actions({ reasons: null })).bar.reasons).toEqual([]);
  });

  it('移出、放进、复制路径都是对着这一条的（防：所有来源共用一份后，点了动到别的那条）', () => {
    const shown = item({ id: 42 });
    const run = actions();
    const info = detailInfo(shown, run);
    const button = {} as HTMLElement;
    info.bar.removeFrom(2);
    info.bar.addTo(button);
    info.bar.copy();
    expect(run.filing.file).toHaveBeenLastCalledWith([shown], 2, false);
    info.bar.confirm(1);
    expect(run.filing.confirm).toHaveBeenCalledWith(shown, 1);
    expect(run.filing.pick).toHaveBeenCalledWith([shown], button);
    expect(run.onCopy).toHaveBeenCalledWith(shown);
  });

  it('知识库藏着时没有知识库、处理两行（防：知识库还没开放，公众号、视频下面先冒出来）', () => {
    const info = detailInfo(item(), actions());
    expect(info.bar.kb).toBeUndefined();
    expect(info.rows.proc).toBeUndefined();
  });

  it('知识库亮着：进过的写条目标题，条目还没读出来写「知识库条目」，没进过是 null（防：进过的显示成「进知识库」按钮）', () => {
    const kb = { entries: [{ id: 5, title: '提示词的结构' }] } as unknown as Kb;
    const onKb = vi.fn();
    expect(detailInfo(item({ kb: 5 }), actions({ kb, onKb })).bar.kb?.title).toBe('提示词的结构');
    expect(detailInfo(item({ kb: 9 }), actions({ kb, onKb })).bar.kb?.title).toBe('知识库条目');
    expect(detailInfo(item(), actions({ kb, onKb })).bar.kb?.title).toBeNull();
    const info = detailInfo(item({ proc: 'failed', media: [{}, {}] as Item['media'] }), actions({ kb, onKb }));
    expect(info.rows.proc).toMatchObject({ state: 'failed', images: 2 });
  });

  it('拖进来的原件丢了、坏了：「处理」那一行不写存了几张原图（防：上面说本机文件已丢失、下面说原图已保存）', () => {
    const one = item({ source: 'image', media: [{}] as Item['media'] });
    expect(detailInfo(one, actions({ onKb: vi.fn() })).rows.proc?.images).toBe(1);
    expect(detailInfo(one, actions({ onKb: vi.fn(), originalLost: true })).rows.proc?.images).toBe(0);
  });

  it('底下那一条的「在访达中显示」显示的是这一条（公众号这条线第 21 张；防：点了显示的是上一条、别的条）', () => {
    const onReveal = vi.fn();
    detailInfo(item({ id: 9 }), actions({ onReveal })).bar.reveal();
    expect(onReveal).toHaveBeenCalledWith(expect.objectContaining({ id: 9 }));
  });
});

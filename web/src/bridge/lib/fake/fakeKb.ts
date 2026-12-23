// 假外框的知识库（第 1 段第 34 张工单，kbProtocol.ts）：读新原型 数据-知识库.js 放在 window.HMK 上的 10 个分类、4 种条目类型和条目，
// 照后台以后回的样子回；进知识库的三步（判断、编译、入库）假装是 AI 做的，照新原型 入库.js 的规矩编。只在网址后面加 ?sources=all 时有（别的检查不碰知识库）。
// 新原型的条目是一节一节的（表、提示框、列表、代码、段落），这里拼成真知识库那样的 Obsidian 写法的 MD；认知时间线是正文最后一张表。
// 入库能撤（撤销记录的 recordCustom）：条目拿掉、两边写上的相关拿掉、那条收藏回到没入库。改了知识库说一声（kb）。
import { KB_ADD_PATH, KB_COMPILE_PATH, KB_DIR_PATH, KB_ENTRY_PATH, KB_JUDGE_PATH, KB_ORDER_PATH, KB_PATH } from '../kbProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import type { FakeState } from './fakeUndo';

type ProtoSection =
  | { kind: 'table'; title: string; head?: string[]; rows: string[][] }
  | { kind: 'callout'; variant: string; title: string; text: string }
  | { kind: 'list'; title: string; items: string[] }
  | { kind: 'code'; title: string; text: string }
  | { kind: 'text'; title: string; paras: [string, string][] };

interface ProtoEntry {
  id: string;
  type: string;
  dir: string;
  title: string;
  date: string;
  updated: string;
  tags: string[];
  source: { item: string; label: string } | null;
  abstract: string;
  sections: ProtoSection[];
  timeline: [string, string][];
  related: string[];
}

/** 后台回的一条（线上的样子） */
interface WireEntry {
  id: number;
  type: string;
  dir: string;
  title: string;
  added_on: string;
  updated_on: string;
  tags: string[];
  source: { item: number | null; label: string } | null;
  abstract: string;
  body: string;
  related: number[];
  path: string;
}

/** Obsidian 提示框认的几种（新原型的 variant 照抄，认不得的当 tip） */
const CALLOUT: Record<string, string> = { tip: 'tip', warning: 'warning', success: 'success', example: 'example' };
const cell = (text: string) => text.replace(/\|/g, '\\|');
const row = (cells: string[]) => `| ${cells.map(cell).join(' | ')} |`;

/** 一节拼成 MD */
function sectionMd(s: ProtoSection): string {
  if (s.kind === 'callout') return `> [!${CALLOUT[s.variant] ?? 'tip'}] ${s.title}\n> ${s.text}`;
  const head = `## ${s.title}\n\n`;
  if (s.kind === 'table') {
    const top = s.head ?? ['字段', '内容'];
    return head + [row(top), row(top.map(() => '---')), ...s.rows.map(row)].join('\n');
  }
  if (s.kind === 'list') return head + s.items.map((one) => `- ${one}`).join('\n');
  if (s.kind === 'code') return `${head}\`\`\`\n${s.text}\n\`\`\``;
  return head + s.paras.map(([kind, text]) => (kind === 'h' ? `### ${text}` : kind === 'quote' ? `> ${text}` : text)).join('\n\n');
}

/** 正文：各节，最后是认知时间线 */
export function entryMd(sections: readonly ProtoSection[], timeline: readonly [string, string][]): string {
  const line = ['## 认知时间线', '', row(['日期', '变化']), row(['---', '---']), ...timeline.map(([on, text]) => row([on, text]))].join('\n');
  return [...sections.map(sectionMd), line].join('\n\n');
}

const LEAD = /^(发现一个|结论先放|先说结论|划重点)|宝藏$|如下$|放这$/;
const END = /[\s，,：:；;—]+$/;
/** 汉字算两个宽、英文字母算一个 */
const wide = (text: string) => [...text].reduce((n, c) => n + (/[⺀-￿]/.test(c) ? 2 : 1), 0);

/** 没有标题的（推文）起一个标题（假装是 AI 起的，新原型 入库.js 的 titleOf）：正文第一句在逗号、冒号、破折号处切成几段，
 *  去掉「发现一个宝藏」「结论先放这」这类引子，从头取到不超过 24 个汉字宽，结尾不留标点 */
export function titleOf(text: string): string {
  const first = (text.split('\n')[0] ?? '').split(/[。！？!?]/)[0] ?? '';
  const segs = first.split(/(?<=[，,：:；;—])/).filter((seg) => !LEAD.test(seg.replace(END, '').trim()));
  let title = '';
  for (const seg of segs) {
    if (title && wide(title + seg) > 48) break;
    title += seg;
  }
  return title.replace(END, '').trim();
}

const SOURCE_WORD: Record<string, string> = { x: '推文', wechat: '公众号', reddit: 'Reddit', web: '网页', xhs: '小红书', ins: 'Instagram', douyin: '抖音', bili: '哔哩哔哩', youtube: 'YouTube', video: '视频', file: '文件' };
const RELATIONS = ['共享概念', '同类对象', '证据支撑'];
const today = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};
const summaryOf = (one: WireEntry) => {
  const { body: _, related: __, path: ___, ...rest } = one;
  return rest;
};
/** 条目文件在哪（和真知识库一样，一个分类一个文件夹，文件名是标题） */
const pathOf = (dir: string, title: string) => `/Users/me/himind资料库/知识库/${dir}/${title.replace(/[/:]/g, '-')}.md`;
const itemTitle = (item: WireItem) => item.article?.title ?? item.note?.title ?? item.video?.title ?? item.file?.name.replace(/\.[^.]+$/, '') ?? null;

export interface FakeKbHooks {
  state(): FakeState;
  setItems(items: WireItem[]): void;
  /** 这几条收藏变了 */
  changed(ids: number[]): void;
  /** 知识库变了 */
  kbChanged(): void;
  recordUndo(custom: (now: FakeState) => { items: WireItem[]; changed: number[] }): number;
  categoryName(id: number): string | undefined;
}

export function fakeKb(hooks: FakeKbHooks) {
  let dirs: string[] = [];
  let types: string[] = [];
  let entries: WireEntry[] = [];
  let next = 1;
  /** 编译好、还没入库的草稿（按收藏的编号） */
  const drafts = new Map<number, WireEntry>();
  /** 判断、编译要等多久（毫秒；检查想快一点可以改小）；read：要名单等多久（检查演机器慢、名单晚到） */
  const wait = { judge: 900, compile: 1500, read: 0 };
  const later = (ms: number, reply: () => FakeReply) => new Promise<FakeReply>((resolve) => setTimeout(() => resolve(reply()), ms));
  const kbBody = () => ({ dirs, types, entries: entries.map(summaryOf) });

  /** 读新原型的知识库；tweetIds：新原型里推文的编号（t05）换成假外框的编号。回进了知识库的那几条收藏（编号 → 条目编号） */
  function load(data: unknown, tweetIds: ReadonlyMap<string, number>): Map<number, number> {
    const proto = data as { dirs?: string[]; types?: string[]; entries?: ProtoEntry[] } | undefined;
    if (!proto?.entries) throw new Error('新原型的知识库数据里没有 entries');
    const idOf = (key: string) => Number(key.replace(/\D/g, ''));
    dirs = [...(proto.dirs ?? [])];
    types = [...(proto.types ?? [])];
    entries = proto.entries.map((e) => ({
      id: idOf(e.id),
      type: e.type,
      dir: e.dir,
      title: e.title,
      added_on: e.date,
      updated_on: e.updated,
      tags: e.tags,
      source: e.source ? { item: tweetIds.get(e.source.item) ?? null, label: e.source.label } : null,
      abstract: e.abstract,
      body: entryMd(e.sections, e.timeline),
      related: e.related.map(idOf),
      path: pathOf(e.dir, e.title),
    }));
    // 新收的在前（同一天的照原来的先后）
    entries.sort((a, b) => b.added_on.localeCompare(a.added_on));
    next = Math.max(0, ...entries.map((e) => e.id)) + 1;
    return new Map(entries.flatMap((e) => (e.source?.item ? [[e.source.item, e.id] as const] : [])));
  }

  function plan(item: WireItem) {
    const names = (item.categories ?? []).map(hooks.categoryName).filter((one): one is string => Boolean(one));
    const guess = names.includes('生图提示词') ? '提示词' : names.includes('Skill') ? '技能与生态' : names.includes('AI 工具') ? '工具与服务' : '方法与框架';
    const text = `${itemTitle(item) ?? ''}\n${item.lead}`;
    const dup = entries.find((e) => e.tags.some((tag) => text.includes(tag)) && e.source?.item !== item.id);
    return {
      title: itemTitle(item) ?? titleOf(item.lead),
      type: '深度参考',
      dir: guess,
      tags: [...names, 'AI'].slice(0, 3),
      why: { type: '外部资料的深度编译，按「深度参考」处理', dir: '按你翻找它的场景归类' },
      dup: dup ? { id: dup.id, title: dup.title } : null,
      dup_choice: '新建条目',
      related: entries.slice(0, 3).map((e, i) => ({ id: e.id, title: e.title, rel: RELATIONS[i], keep: i === 0 })),
    };
  }

  interface Asked {
    item?: unknown;
    dir?: unknown;
    title?: unknown;
    type?: unknown;
    tags?: unknown;
    related?: unknown;
    name?: unknown;
    dirs?: unknown;
  }

  function draft(item: WireItem, asked: Asked): WireEntry {
    const word = SOURCE_WORD[item.source] ?? '收藏';
    const summary = item.article?.summary ?? item.file?.summary ?? '';
    const paras = item.lead.split('\n').filter((line) => line.trim());
    return {
      id: 0,
      type: String(asked.type),
      dir: String(asked.dir),
      title: String(asked.title),
      added_on: today(),
      updated_on: today(),
      tags: (asked.tags as string[]) ?? [],
      source: { item: item.id, label: `${word} · ${item.author_name || itemTitle(item) || item.author_handle}` },
      // 没有现成摘要的不拿正文第一句凑：它就在下面「内容详情」里，凑上去是同一句话连着出现
      abstract: summary ? summary.slice(0, 120) : '（AI 写：一两句话说清这条讲了什么、对你有什么用）',
      body: entryMd(
        [
          { kind: 'text', title: '内容详情', paras: paras.map((one) => ['p', one]) },
          { kind: 'callout', variant: 'tip', title: '和我的关系', text: '（AI 按你的读者画像写：能用在哪类文章、给读者什么价值）' },
          { kind: 'callout', variant: 'warning', title: '局限和坑', text: '（AI 写：限制、注意事项）' },
          { kind: 'callout', variant: 'success', title: '决策建议', text: '（AI 写：值不值得深入、怎么用最划算）' },
        ],
        [[today(), '首次入库']],
      ),
      related: Array.isArray(asked.related) ? (asked.related as number[]).filter((id) => entries.some((e) => e.id === id)) : [],
      path: pathOf(String(asked.dir), String(asked.title)),
    };
  }

  function add(item: WireItem, asked: Asked): FakeReply {
    const made = { ...(drafts.get(item.id) ?? draft(item, asked)), id: next++ };
    drafts.delete(item.id);
    const linked = entries.filter((e) => made.related.includes(e.id) && !e.related.includes(made.id));
    // 放最前面：同一天入库的，刚入的排在最上面
    entries = [made, ...entries.map((e) => (linked.includes(e) ? { ...e, related: [...e.related, made.id] } : e))];
    hooks.setItems(hooks.state().items.map((one) => (one.id === item.id ? { ...one, kb: made.id } : one)));
    const undo = hooks.recordUndo((now) => {
      entries = entries.filter((e) => e.id !== made.id).map((e) => (e.related.includes(made.id) ? { ...e, related: e.related.filter((id) => id !== made.id) } : e));
      hooks.kbChanged();
      return { items: now.items.map((one) => (one.id === item.id ? (({ kb: _, ...rest }) => rest)(one) : one)), changed: [item.id] };
    });
    hooks.changed([item.id]);
    hooks.kbChanged();
    return { status: 200, body: { entry: made.id, undo } };
  }

  function answer(method: string, path: string, params: URLSearchParams, raw: string | undefined): FakeReply | Promise<FakeReply> | null {
    if (!path.startsWith(KB_PATH)) return null;
    if (method === 'GET' && path === KB_PATH) return wait.read ? later(wait.read, () => ({ status: 200, body: kbBody() })) : { status: 200, body: kbBody() };
    if (method === 'GET' && path === KB_ENTRY_PATH) {
      const found = entries.find((e) => e.id === Number(params.get('id')));
      return found ? { status: 200, body: found } : { status: 404, body: { error: '没有这一条' } };
    }
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    let asked: Asked;
    try {
      asked = JSON.parse(raw ?? '') as Asked;
    } catch {
      return { status: 400, body: { error: '正文读不懂' } };
    }
    if (path === KB_DIR_PATH) {
      const name = typeof asked.name === 'string' ? asked.name.trim() : '';
      if (!name) return { status: 400, body: { error: '分类要有名字' } };
      if (dirs.includes(name)) return { status: 409, body: { error: `已有名为「${name}」的分类` } };
      dirs = [...dirs, name];
      hooks.kbChanged();
      return { status: 200, body: kbBody() };
    }
    if (path === KB_ORDER_PATH) {
      const order = asked.dirs;
      if (!Array.isArray(order) || order.length !== dirs.length || !dirs.every((one) => order.includes(one))) return { status: 400, body: { error: 'dirs 要正好是现在的全部分类' } };
      dirs = [...(order as string[])];
      hooks.kbChanged();
      return { status: 200, body: kbBody() };
    }
    const item = hooks.state().items.find((one) => one.id === asked.item);
    if (!item) return { status: 404, body: { error: '此收藏不存在' } };
    if (path === KB_JUDGE_PATH) return later(wait.judge, () => ({ status: 200, body: plan(item) }));
    if (typeof asked.title !== 'string' || typeof asked.type !== 'string' || typeof asked.dir !== 'string') return { status: 400, body: { error: '要写标题、类型、分类' } };
    if (path === KB_COMPILE_PATH)
      return later(wait.compile, () => {
        const made = draft(item, asked);
        drafts.set(item.id, made);
        return { status: 200, body: made };
      });
    if (path === KB_ADD_PATH) return add(item, asked);
    return { status: 404, body: { error: `没有这条路：${path}` } };
  }

  return { load, answer, wait, entries: () => entries };
}

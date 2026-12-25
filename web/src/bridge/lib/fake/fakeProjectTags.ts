// 假外框里的标签表和待确认的建议（GitHub这条线第 15 张，照后台的 GitHubTags 回）：表里有几个打底的，加上编造的项目正用着的；
// 改名、合并、删除记成「这个名字现在叫什么」，项目上的介绍照它换（renamed），撤销整份放回去。检查经 window.__fakeShell.projectTags 摆布。
import type { ProjectIntro } from '../projectIntro';
import { PROJECT_TAGS_CHANGE_PATH, PROJECT_TAGS_PATHS, type TagChange, type TagProposal } from '../projectTagsProtocol';
import type { WireItem } from '../protocol';
import type { FakeArticles } from './fakeArticle';
import { fakeIntro } from './fakeIntros';
import type { createUndoLog } from './fakeUndo';

export interface FakeProjectTagsControls {
  /** 表里有哪些，值是写给 AI 的说明 */
  table: Record<string, string>;
  proposals: TagProposal[];
  /** 摆了就改不成，照它的原话 */
  problem: string | null;
}

/** 没用上的也列着 */
const TABLE = ['知识库问答', '本地 AI', '开发工具', '设计素材', '视频制作'];
const PER_PROJECT = 4;
const same = (one: string, other: string) => one.toLowerCase() === other.toLowerCase();

/** 要用假外框里的：列表的几条、每个项目点开是什么样 */
type Around = () => { items: readonly WireItem[]; articles: FakeArticles };

export function fakeProjectTags(around: Around, deliver: (message: unknown) => void, undos: () => ReturnType<typeof createUndoLog>) {
  const controls: FakeProjectTagsControls = { table: Object.fromEntries(TABLE.map((name) => [name, ''])), proposals: [], problem: null };
  /** 改过的名字：现在叫什么；删掉的是 null */
  let names = new Map<string, string | null>();
  /** 同意建议时贴上的 */
  let added = new Map<number, string[]>();

  const projects = () => around().items.filter((item) => item.source === 'github' && !item.trashed);
  /** 项目上现在贴着的 */
  const worn = (id: number, tags: readonly string[]) => {
    const now = (tag: string): string | null => (names.has(tag) ? names.get(tag)! : tag);
    return [...new Set([...tags, ...(added.get(id) ?? [])].flatMap((tag) => now(tag) ?? []))];
  };
  /** 点开看过、改过的照那一份；没有的照项目的名字 */
  const introOf = (item: WireItem): ProjectIntro | undefined => {
    const intro = around().articles.get(item.id)?.project?.intro ?? fakeIntro(item.lead.replace(/-\d+$/, ''), item.article?.summary ?? '')?.intro;
    return intro && { ...intro, tags: worn(item.id, intro.tags) };
  };
  const counts = (part: 'tags' | 'tech', table: readonly string[]) => {
    const found = new Map(table.map((name) => [name, 0]));
    for (const item of projects()) for (const tag of introOf(item)?.[part] ?? []) found.set(tag, (found.get(tag) ?? 0) + 1);
    return [...found].map(([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count);
  };
  const usage = () => counts('tags', Object.keys(controls.table));
  const list = () => ({
    usage: usage().map((one) => ({ ...one, ...(controls.table[one.name] ? { note: controls.table[one.name] } : {}) })),
    tech: counts('tech', []),
    proposals: controls.proposals,
  });

  /** 从 was 改叫 to：原来改过的也跟着走 */
  const rename = (was: string, to: string | null) => {
    names = new Map([...names].map(([from, now]) => [from, now === was ? to : now]));
    names.set(was, to);
    if (to) names.delete(to);
    const { [was]: note = '', ...rest } = controls.table;
    controls.table = to ? { ...rest, [to]: rest[to] || note } : rest;
  };
  const no = (status: number, error: string) => ({ status, body: { error } });

  function change(sent: TagChange) {
    if (controls.problem) return no(502, controls.problem);
    const known = usage(), table = { table: controls.table, proposals: controls.proposals, names, added };
    const taken = (name: string, but: readonly string[] = []) => known.find((one) => same(one.name, name) && !but.includes(one.name));
    const using = (tags: readonly string[]) => projects().filter((item) => introOf(item)?.tags.some((tag) => tags.includes(tag))).length;
    let moved = 0, full = 0;
    if (sent.action === 'add') {
      const other = taken(sent.name);
      if (other) return no(409, `已有标签「${other.name}」`);
      controls.table = { ...controls.table, [sent.name]: sent.note ?? '' };
    } else if (sent.action === 'edit') {
      const to = sent.to ?? sent.name, other = taken(to, [sent.name]);
      if (other) return no(409, `已有标签「${other.name}」`);
      if (to !== sent.name) {
        moved = using([sent.name]);
        rename(sent.name, to);
      }
      if (sent.note !== undefined) controls.table = { ...controls.table, [to]: sent.note };
    } else if (sent.action === 'merge') {
      const other = taken(sent.to, sent.names);
      if (other) return no(409, `已有标签「${other.name}」`);
      const gone = sent.names.filter((name) => name !== sent.to);
      moved = using(gone);
      for (const name of gone) rename(name, sent.to);
    } else if (sent.action === 'delete') {
      moved = using([sent.name]);
      rename(sent.name, null);
    } else {
      const one = controls.proposals.find((each) => each.id === sent.proposal);
      if (!one) return no(404, '此建议不存在，可能已处理');
      controls.proposals = controls.proposals.filter((each) => each !== one);
      if (sent.action !== 'ignore' && one.kind === 'tag') {
        const tag = sent.action === 'fold' && 'to' in sent ? sent.to : one.name;
        controls.table = { [tag]: '', ...controls.table };
        added = new Map(added);
        for (const { id } of one.projects) {
          const item = projects().find((each) => each.id === id), tags = item && introOf(item)?.tags;
          if (!tags || tags.length >= PER_PROJECT) full += tags ? 1 : 0;
          else (added.set(id, [...(added.get(id) ?? []), tag]), (moved += 1));
        }
      } else if (sent.action !== 'ignore') moved = one.projects.length;
    }
    const ids = projects().map((item) => item.id);
    const undo = undos().recordCustom((now) => {
      ({ names, added } = table);
      controls.table = table.table;
      controls.proposals = table.proposals;
      return { items: now.items, changed: ids };
    });
    deliver({ type: 'changed', ids });
    return { status: 200, body: { tags: list(), projects: moved, ...(full ? { full } : {}), undo } };
  }

  async function answer(method: string, path: string, raw?: string) {
    if (path === PROJECT_TAGS_CHANGE_PATH) return method === 'POST' ? change(JSON.parse(raw ?? '{}') as TagChange) : no(405, `${path} 不收 ${method}`);
    return method === 'GET' ? { status: 200, body: list() } : no(405, `${path} 不收 ${method}`);
  }
  return { controls, paths: PROJECT_TAGS_PATHS, answer, introOf };
}

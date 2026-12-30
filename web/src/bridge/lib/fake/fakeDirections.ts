// 假外框的拆解方向（设置「知识库」那一页）：名单、改这个方向的几栏和词表、恢复自带的说明、新建、排序、删除，和试跑。
// 改了就记着，「存到知识库」的小窗照它列；拆解方向以外的改动交给别处。字全是编的日常小事。
// 页面地址写 ?kbstudy=1 看开着「每存一条，自己读一遍」的样子。
import type { FakeReply } from './fakePages';
import { countOf, ideaCounts } from './fakeLibrary';
import { DIRECTIONS, GROUPS } from './fakeLibraryWords';
import { KNOWLEDGE_CHANGE_PATH, KNOWLEDGE_DIRECTIONS_PATH } from '../knowledge/api';
import { EXTRACT_TRY_PATH } from '../knowledge/extractApi';
import { fakeStudy } from './fakeStudy';
import { later } from './pace';

interface Held {
  id: string;
  name: string;
  icon: string;
  when: string;
  when_not?: string;
  use: string;
  group?: string;
  on: boolean;
  preset: boolean;
  settles: boolean;
  /** 沉淀着才有：关了「沉淀到知识树」就照旧单列一页 */
  on_tree?: boolean;
  /** 改过名的没有：照用户的叫 */
  label?: string;
  builtin: boolean;
  version: string;
  body: string;
  blanks?: { name: string; text?: string }[];
  entries: number;
  outdated: number;
}

/** 自带四个、和用户留着的那一份各写着什么 */
const WROTE: Record<string, { when: string; whenNot?: string; body: string }> = {
  d0000000001: { when: '讲清了一件事怎么做、为什么', whenNot: '只是发个心情、晒张图', body: '把能单独记住的结论一条一条拆出来，每条带上原文里的依据。' },
  d0000000002: { when: '给了一段能直接拿去用的话', body: '原样抄下提示词，配上它做出来的样子，按用途分组。' },
  d0000000003: { when: '写法值得学的长文', body: '说清开头怎么起、中间怎么排、结尾怎么收，按招数分组。' },
  d0000000004: { when: '能引出一篇东西的现象和问题', body: '一条一个题目，写上给谁看、从哪个角度写。' },
  d0000000005: { when: '介绍了一个能打开就用的东西', body: '记下它叫什么、能做什么、在哪打开，按用途分组。' },
};

/** 一次改动发来的 */
interface Change {
  op?: string;
  id?: string;
  ids?: string[];
  field?: string;
  text?: string;
  on?: boolean;
  kind?: string;
  name?: string;
  when?: string;
  use?: string;
}

const splitWords = (text: string) => text.split(/[、\n]/).map((word) => word.trim()).filter(Boolean);
const no = (status: number, error: string): FakeReply => ({ status, body: { error } });
const done = (id?: string): FakeReply => ({ status: 200, body: { turn: 't0000000001', topics: [], ...(id ? { id } : {}) } });

export function fakeDirections(push: (ids: string[]) => void) {
  const study = fakeStudy(push);
  const [onTree] = DIRECTIONS;
  let list: Held[] = DIRECTIONS.map((d) => ({
    id: d.id, name: d.name, icon: d.icon, when: WROTE[d.id]?.when ?? '', ...(WROTE[d.id]?.whenNot ? { when_not: WROTE[d.id]!.whenNot } : {}), use: d.use,
    ...('group' in d ? { group: d.group } : {}), on: true, preset: true, settles: d.settles, builtin: !('own' in d), version: 'a1b2c3d4e5f6',
    body: WROTE[d.id]?.body ?? '',
    ...(d.name === '选题' ? { blanks: [{ name: '写给谁看' }] } : {}), entries: countOf(d.use), outdated: 0,
  }));
  const words = [
    { name: '用途', items: [...GROUPS.copy!, ...GROUPS.open!] },
    { name: '招数', items: [...GROUPS.read!] },
  ];
  let made = 0;
  let tries = 0;

  /** 改一个方向的一栏；不是这里管的回 null */
  const edit = (change: Change): FakeReply | null => {
    const { id = '', field = '', text = '' } = change;
    if (id === 'words') {
      const found = words.find((one) => one.name === field);
      if (found) found.items = splitWords(text);
      else words.push({ name: field, items: splitWords(text) });
      return done();
    }
    if (!id.startsWith('d')) return null;
    const one = list.find((d) => d.id === id);
    if (!one) return no(404, '找不到这个拆解方向，可能已被删除');
    if (field === 'on' || field === 'preset' || field === 'settles') one[field] = change.on === true;
    else if (field === 'name') {
      if (list.some((d) => d !== one && d.name === text)) return no(409, `已有名为「${text}」的拆解方向`);
      one.name = text;
    } else if (field === 'when' || field === 'when_not' || field === 'use' || field === 'group' || field === 'body') one[field] = text;
    else {
      const blank = one.blanks?.find((b) => b.name === field);
      if (!blank) return no(400, `这个方向没有「${field}」这一格`);
      blank.text = text;
    }
    return done();
  };

  const apply = (change: Change): FakeReply | null => {
    const id = change.id ?? '';
    if (change.op === 'edit') return edit(change);
    if (change.op === 'create' && change.kind === 'direction') {
      const name = change.name ?? '';
      if (list.some((d) => d.name === name)) return no(409, `已有名为「${name}」的拆解方向`);
      const fresh: Held = {
        id: `d${String((made += 1) + 100).padStart(10, '0')}`, name, icon: 'list', when: change.when ?? '', use: change.use ?? 'read',
        on: true, preset: false, settles: false, builtin: false, version: 'a1b2c3d4e5f6', body: change.text ?? '', entries: 0, outdated: 0,
      };
      list.push(fresh);
      return done(fresh.id);
    }
    if (change.op === 'order' && change.ids?.[0]?.startsWith('d')) {
      const at = (d: Held) => (change.ids!.includes(d.id) ? change.ids!.indexOf(d.id) : change.ids!.length);
      list = [...list].sort((a, b) => at(a) - at(b));
      return done();
    }
    if (!id.startsWith('d')) return null;
    if (change.op === 'reset') {
      const one = list.find((d) => d.id === id);
      if (!one?.builtin) return no(400, '这一项不能恢复');
      one.body = WROTE[id]!.body;
      return done();
    }
    if (change.op === 'remove') {
      list = list.filter((d) => d.id !== id);
      return done();
    }
    return null;
  };

  /** 试跑拆出来的两条 */
  const tried = () => ({
    state: 'done',
    entries: [
      {
        title: '发酸先磨细一格', summary: '手冲发酸，多半是磨得粗、水流得太快。', fields: [{ name: '用途', text: '调味道' }],
        body: '一次只拧一格，冲一杯尝一杯。', quotes: ['水流得太快，只剩酸'], claims: [{ text: '两样一起改，不知道是谁起的作用', kind: '做法' }],
      },
      { title: '浅烘要高一点的水温', summary: '九十二度以上。', quotes: ['浅烘我都用九十二度往上'] },
    ],
    dropped: [{ text: '冷水泡一夜', why: '原文中没有这一处' }],
  });

  return {
    study: study.controls,
    answer(method: string, path: string, query: URLSearchParams, raw: string | undefined): FakeReply | Promise<FakeReply> | null {
      const read = study.answer(method, path, query, raw);
      if (read) return read;
      if (path === KNOWLEDGE_DIRECTIONS_PATH && method === 'GET') {
        const none = { unwritten: 0, written: 0, passed: 0 };
        const grows = (d: Held) => d.id === onTree!.id && d.settles;
        const label = (d: Held) => (d.name === onTree!.name && 'label' in onTree! ? { label: onTree.label } : {});
        const marked = list.map((d) => ({
          ...d,
          ...(grows(d) ? { on_tree: true, ...label(d) } : {}),
          ...(d.builtin && d.body !== WROTE[d.id]!.body ? { edited: true } : {}),
          ...(d.use === 'pick' ? { ideas: d.builtin ? ideaCounts() : none } : {}),
        }));
        return { status: 200, body: { directions: marked, words, ...(study.controls.on ? { studies: true } : {}) } };
      }
      if (path === KNOWLEDGE_CHANGE_PATH && method === 'POST') return apply(JSON.parse(raw || '{}') as Change);
      if (path !== EXTRACT_TRY_PATH) return null;
      if (method === 'POST') return { status: 200, body: { id: `y${String((tries += 1)).padStart(10, '0')}` } };
      return query.get('id') ? new Promise((resolve) => later('extract', () => resolve({ status: 200, body: tried() }))) : no(404, '找不到这次试跑');
    },
  };
}

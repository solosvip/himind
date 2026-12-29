// 假后台里用户改提示词的那几条路（提示词第 06 张，照后台 app/Sources/Agent/Prompts/Library+PromptChanges.swift 回）：
// 标星、题目、分类、换图、废纸篓、分类表。每样记一步撤销（fakeUndo.ts 的 recordCustom），撤的时候只改回当时动过的那一样。
import type { FakeReply } from './fakePages';
import { isShown, type FakePictures } from './fakePromptPictures';
import type { createUndoLog } from './fakeUndo';
import type { WireCategory, WirePrompt } from './promptSamples';
import { MAX_NAME } from '../categoryProtocol';
import { PROMPT_PICTURES_PATH, type PictureTile } from '../promptPicturesProtocol';
import {
  EDIT_PROMPT_PATH, MAX_PROMPT_TITLE, PROMPT_CATEGORIES_PATH, PURGE_PROMPTS_PATH, REMOVE_PROMPT_CATEGORY_PATH, RENAME_PROMPT_CATEGORY_PATH, STAR_PROMPT_PATH,
  TRASH_PROMPTS_PATH, type PromptKind,
} from '../promptsProtocol';

export const EDIT_PATHS = [
  STAR_PROMPT_PATH, EDIT_PROMPT_PATH, TRASH_PROMPTS_PATH, PURGE_PROMPTS_PATH, PROMPT_CATEGORIES_PATH, RENAME_PROMPT_CATEGORY_PATH, REMOVE_PROMPT_CATEGORY_PATH,
  PROMPT_PICTURES_PATH,
];

export type RecordUndo = ReturnType<typeof createUndoLog>['recordCustom'];

interface Kept {
  list: WirePrompt[];
  categories: WireCategory[];
  /** 存着的换成这样，说这几条变了 */
  change(ids: number[], next: (was: WirePrompt[]) => WirePrompt[]): void;
  /** 一条能换成哪几张 */
  pictures(prompt: WirePrompt): FakePictures;
}

interface Body {
  id?: number;
  ids?: number[];
  all?: boolean;
  starred?: boolean;
  trashed?: boolean;
  title?: string;
  category?: number;
  kind?: PromptKind;
  name?: string;
  url?: string;
  tile?: PictureTile;
}

const no = (status: number, error: string): FakeReply => ({ status, body: { error } });
const yes = (body: unknown): FakeReply => ({ status: 200, body });
const GONE = '找不到这条提示词，可能已被删除', NO_CATEGORY = '此分类不存在，可能已被删除';

export function fakePromptEdits(kept: Kept, recordUndo: RecordUndo) {
  /** 说这几条变了；undo 是怎么撤，撤完再说一遍 */
  const step = (ids: number[], next: (was: WirePrompt[]) => WirePrompt[], undo: () => void): number => {
    kept.change(ids, next);
    return recordUndo((now) => {
      undo();
      kept.change(ids, (was) => was);
      return { items: now.items, changed: [] };
    });
  };
  const write = (id: number, change: Partial<WirePrompt>) => (was: WirePrompt[]) => was.map((one) => (one.id === id ? { ...one, ...change } : one));

  /** 几条的一两样换掉；撤的时候各改回各的 */
  function put<K extends keyof WirePrompt>(ids: number[], to: Pick<WirePrompt, K>): FakeReply {
    const keys = Object.keys(to) as K[], touched = kept.list.filter((one) => ids.includes(one.id) && keys.some((key) => one[key] !== to[key]));
    const were = touched.map((one) => [one.id, Object.fromEntries(keys.map((key) => [key, one[key]]))] as const), changed = touched.map((one) => one.id);
    if (!changed.length) return yes({ changed });
    const back = () => void (kept.list = were.reduce((list, [id, was]) => write(id, was as Partial<WirePrompt>)(list), kept.list));
    return yes({ changed, undo: step(changed, (was) => changed.reduce((list, id) => write(id, to)(list), was), back) });
  }

  function edit({ id = 0, title, category }: Body): FakeReply {
    if (!kept.list.some((one) => one.id === id)) return no(404, GONE);
    if (title === undefined) {
      const to = kept.categories.find((one) => one.id === category);
      return to ? put([id], { kind: to.kind, category: to.id, filed: true }) : no(404, NO_CATEGORY);
    }
    const written = title.replace(/\s+/g, ' ').trim();
    if (!written) return no(400, '题目不能为空');
    return written.length > MAX_PROMPT_TITLE ? no(400, `题目最多 ${MAX_PROMPT_TITLE} 个字`) : put([id], { title: written });
  }

  function swap({ id = 0, url, tile }: Body): FakeReply {
    const its = kept.list.find((one) => one.id === id);
    if (!its) return no(404, GONE);
    if (its.item === undefined) return no(409, '原收藏已删除，没有可更换的图片');
    const to = kept.pictures(its).choices.find((one) => one.url === url && JSON.stringify(one.tile) === JSON.stringify(tile));
    if (!to) return no(400, tile ? '这张图上没有这一格' : '原收藏中没有这张图，或者还没有下载');
    return isShown(its, to) ? yes({ changed: [] }) : put([id], { media: [...to.media, ...its.media.filter((one) => one.role === 'reference')] });
  }

  function purge({ ids, all }: Body): FakeReply {
    const purged = kept.list.filter((one) => one.trashed && (all || ids?.includes(one.id))).map((one) => one.id);
    if (purged.length) kept.change(purged, (was) => was.filter((one) => !purged.includes(one.id)));
    return yes({ purged });
  }

  /** 分类的名字能不能用；except：改名时它自己 */
  function checked(raw = '', kind: PromptKind, except?: number): string | FakeReply {
    const name = raw.trim();
    if (!name) return no(400, '分类名称不能为空');
    if (name.length > MAX_NAME) return no(400, `分类名称最多 ${MAX_NAME} 个字`);
    return kept.categories.some((one) => one.kind === kind && one.name === name && one.id !== except) ? no(409, `已有名为「${name}」的分类`) : name;
  }

  function add({ kind = 'image', name: raw }: Body): FakeReply {
    const name = checked(raw, kind), was = kept.categories;
    if (typeof name !== 'string') return name;
    const made: WireCategory = { id: Math.max(...was.map((one) => one.id), 30) + 1, kind, name, own: true };
    const at = was.findIndex((one) => one.kind === kind && one.rest);
    kept.categories = [...was.slice(0, at), made, ...was.slice(at)];
    return yes({ ...made, undo: step([], (list) => list, () => drop(made)) });
  }

  /** 拿掉一个分类：里面的归到「其他」，回是哪几条 */
  function drop({ id, kind }: WireCategory): number[] {
    const rest = kept.categories.find((one) => one.kind === kind && one.rest)!.id, inside = kept.list.filter((one) => one.category === id).map((one) => one.id);
    kept.categories = kept.categories.filter((one) => one.id !== id);
    kept.list = inside.reduce((list, one) => write(one, { category: rest })(list), kept.list);
    return inside;
  }

  function shape(path: string, { id, name: raw }: Body): FakeReply {
    const its = kept.categories.find((one) => one.id === id), was = kept.categories;
    if (!its) return no(404, NO_CATEGORY);
    if (its.rest) return no(409, `「${its.name}」不能重命名或删除`);
    if (path === RENAME_PROMPT_CATEGORY_PATH) {
      const name = checked(raw, its.kind, its.id);
      if (typeof name !== 'string') return name;
      kept.categories = was.map((one) => (one === its ? { ...its, name } : one));
      kept.change([], (list) => list);
      return yes({ ...its, name });
    }
    const changed = drop(its);
    const back = () => {
      kept.categories = was;
      kept.list = changed.reduce((list, one) => write(one, { category: its.id })(list), kept.list);
    };
    return yes({ changed, undo: step(changed, (list) => list, back) });
  }

  return function answer(path: string, body: Body): FakeReply {
    if (path === STAR_PROMPT_PATH) return kept.list.some((one) => one.id === body.id) ? put([body.id!], { starred: body.starred === true }) : no(404, GONE);
    if (path === EDIT_PROMPT_PATH) return edit(body);
    if (path === PROMPT_PICTURES_PATH) return swap(body);
    if (path === TRASH_PROMPTS_PATH) {
      // 已经在里面的不算动过：时间照旧
      const ids = (body.ids ?? []).filter((id) => kept.list.some((one) => one.id === id && !one.trashed === body.trashed));
      return put(ids, { trashed: body.trashed ? new Date().toISOString() : undefined });
    }
    if (path === PURGE_PROMPTS_PATH) return purge(body);
    return path === PROMPT_CATEGORIES_PATH ? add(body) : shape(path, body);
  };
}

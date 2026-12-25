// 分类那几条怎么发（后台的 CategoryAPI，第 13 张工单，categoryProtocol.ts）。shell.ts 把要一回、改一回交过来。
import {
  CATEGORIES_PATH,
  FILE_PATH,
  ICON_PATH,
  NOTE_PATH,
  MOVE_PATH,
  ORDER_PATH,
  parseCategories,
  parseCategory,
  parseRemoved,
  parseShelf,
  REMOVE_PATH,
  RENAME_PATH,
  SHELF_PATH,
  SHELVE_PATH,
  type Category,
  type ShelvedCategory,
} from './categoryProtocol';
import { parseMarked } from './markProtocol';
import type { Result } from './shell';
import { undoable, type Undoable } from './trashProtocol';

/** 分类（后台的 CategoryAPI，第 13 张工单）；没改成的 ok 是 false、message 说为什么（名字重了、分类刚删掉……）。
 * 新建、删掉、放进移出能撤（第 15 张）：回话带撤销编号；改名、排顺序、挪上一层不能撤 */
export interface CategoryApi {
  /** 全部分类，照侧栏的顺序 */
  list(): Promise<Result<Category[]>>;
  /** 新建一个（排在同一层的最后），回它；parent 是建在哪个分类下面，source 是建在这个来源自己的那一套里（共用的不写） */
  create(name: string, parent?: number, source?: string): Promise<Result<Undoable<Category>>>;
  rename(id: number, name: string): Promise<Result<Category>>;
  /** 换图标（工具/分类图标名单.tsv 里的名字）；null 是改回照名字自动配 */
  setIcon(id: number, icon: string | null): Promise<Result<Category>>;
  /** 改说明；null 是删掉 */
  setNote(id: number, note: string | null): Promise<Result<Category>>;
  /** 删掉一个：里面的收藏不删；回原来在里面的那几条（后台也会说它们变了）。children 是连子分类一起删，不然子分类升到最上层 */
  remove(id: number, children?: boolean): Promise<Result<Undoable<number[]>>>;
  /** 停用一个，连子分类一起：里面的搬到 to，null 是尚未归类。回原来在里面的那几条 */
  shelve(id: number, to: number | null): Promise<Result<Undoable<number[]>>>;
  /** 停用着的，后停的在前 */
  shelf(): Promise<Result<ShelvedCategory[]>>;
  /** 重新启用；id 是 ShelvedCategory 的 */
  unshelve(id: number): Promise<Result<Category>>;
  /** 照 ids 的顺序排（要正好是现在的全部分类），回排好的 */
  order(ids: number[]): Promise<Result<Category[]>>;
  /** 挪到 parent 下面；null 是挪回最上层。回挪好的全部 */
  move(id: number, parent: number | null): Promise<Result<Category[]>>;
  /** 几条放进（add）、移出一个分类，回真的变了的那几条（后台也会说它们变了） */
  file(ids: number[], category: number, add: boolean): Promise<Result<Undoable<number[]>>>;
}

export function categoryApi({ get, send }: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what?: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): CategoryApi {
  return {
    list: () => get(CATEGORIES_PATH, [], parseCategories, '分类'),
    create: (name, parent, source) => send('POST', CATEGORIES_PATH, { name, parent, source }, undoable(parseCategory), '分类'),
    rename: (id, name) => send('POST', RENAME_PATH, { id, name }, parseCategory, '分类'),
    setIcon: (id, icon) => send('POST', ICON_PATH, { id, icon }, parseCategory, '分类'),
    setNote: (id, note) => send('POST', NOTE_PATH, { id, note }, parseCategory, '分类'),
    remove: (id, children) => send('POST', REMOVE_PATH, { id, children }, undoable(parseRemoved), '分类'),
    shelve: (id, to) => send('POST', SHELVE_PATH, { id, to: to ?? undefined }, undoable(parseRemoved), '分类'),
    shelf: () => get(SHELF_PATH, [], parseShelf, '停用的分类'),
    unshelve: (id) => send('POST', SHELF_PATH, { id }, parseCategory, '分类'),
    order: (ids) => send('POST', ORDER_PATH, { ids }, parseCategories, '分类'),
    move: (id, parent) => send('POST', MOVE_PATH, { id, parent }, parseCategories, '分类'),
    file: (ids, category, add) => send('POST', FILE_PATH, { ids, category, add }, undoable(parseMarked), '分类'),
  };
}

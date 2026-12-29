// 用户改提示词的几样（提示词第 06、13 张）：标星、改题目、换分类、换图、移到废纸篓、放回、彻底删除，和各类的分类表。
// 窗口里当场就变，不等后台；没改成的退回去、说为什么。能撤的都进撤销记录（undo 模块，和收藏那边是同一份，⌘Z 撤的也是它）。
// 眼前看得见的（标星、改题目、换图）不另说；结果不在眼前的出提示条，带「撤销」。
// 正展开着的要离开眼前（删掉、放回、换到另一类）：先收起来，看得见它回到哪一格，再拿走（fold）。
import type { PictureChoice, Prompt, PromptCategory, PromptKind, PromptPictures, Result, WindowShell } from '../../bridge';
import type { IconName } from '../../icons';
import { askConfirm, showToast, type ToastAction } from '../../parts';
import { countText } from '../../shared';
import { nameOf as nameOfItems, recordUndo, undoFromToast } from '../../undo';
import type { Bundle } from './bundles';
import { KIND_NAMES } from './kinds';
import { promptData } from './promptData';
import { shelved } from './shelves';
import { narrowed, promptView } from './view';

export interface PromptChanges {
  star(prompt: Prompt): Promise<void>;
  /** 改成了回 true（和原来一样的也算）。again：没改成时，提示条上多一颗「接着改」 */
  retitle(prompt: Prompt, title: string, again?: () => void): Promise<boolean>;
  /** 换到这个分类；它是哪一类的就去哪一类 */
  move(prompt: Prompt, to: PromptCategory): Promise<void>;
  /** 新建一个分类并放进去，一步撤销；建成了回 true。again 同上 */
  moveToNew(prompt: Prompt, name: string, again?: () => void): Promise<boolean>;
  /** 能换成哪几张图、哪几段视频；没要到的说一声，回 null。what 是在做什么：「更换图片」「添加图片」 */
  pictures(prompt: Prompt, what: string): Promise<PromptPictures | null>;
  /** 换上这一张，墙上也换好了回 true。连着点几张的，一张换完再换下一张 */
  swap(prompt: Prompt, to: PictureChoice, what: string): Promise<boolean>;
  /** 移到废纸篓；已经在里面的是彻底删除，先确认 */
  remove(prompt: Prompt): Promise<void>;
  /** 整个合集移到废纸篓，一步撤得回来 */
  removeBundle(bundle: Bundle): Promise<void>;
  putBack(prompt: Prompt): Promise<void>;
  /** 清空废纸篓，先确认 */
  empty(): Promise<void>;
  addCategory(kind: PromptKind, name: string): Promise<PromptCategory | null>;
  renameCategory(category: PromptCategory, name: string): Promise<boolean>;
  removeCategory(category: PromptCategory): Promise<void>;
}

type Refused = Extract<Result<unknown>, { ok: false }>;
const BIN = '废纸篓';
const GONE = '删除后无法恢复，也不能用 ⌘Z 撤销。', KEPT = '原收藏不受影响。';

/** 提示条、撤销记录里怎么叫它 */
export const nameOf = ({ title }: Pick<Prompt, 'title'>): string => nameOfItems([{ lead: title }]);

let told: { text: string; close(): void } | null = null;
function refuse(failed: string, { reason, message }: Refused, again?: () => void): false {
  const text = `${failed}：${reason === 'offline' ? '无法连接后台' : message}`, actions = again ? [{ label: '接着改', onClick: again }] : [];
  // 在小面板里没存成、点别处又存了一回：同一句换成新的，不叠两条
  if (told?.text === text) told.close();
  told = { text, close: showToast(text, { icon: 'alert', actions }).close };
  return false;
}

/** 换图的排成一队：同时发出去，谁先换上说不准，撤销的先后也会乱 */
let swapping: Promise<unknown> = Promise.resolve();

/** fold：这一条正展开着的话收起来，收完了回话；没有墙的地方（侧栏）不用给 */
export function promptChanges(shell: WindowShell, fold: (id: number) => Promise<void> = async () => undefined): PromptChanges {
  const { prompts: api } = shell, data = promptData(shell), view = promptView(shell);

  type Beside = { after?: () => void; more?: ToastAction[] };
  /** 记一步撤销，说一声；more 是「撤销」后面的一颗 */
  const say = (text: string, icon: IconName, label: string, steps: readonly (number | null)[], { after, more = [] }: Beside = {}) => {
    const entry = recordUndo({ label, items: [], steps, after });
    showToast(text, { icon, actions: [...(entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : []), ...more] });
  };

  /** 换了分类以后说一声；眼前没有它了的（去了别的类，或者别的组），带一颗「查看」 */
  const moved = ({ id, kind }: Prompt, to: PromptCategory, label: string, steps: readonly (number | null)[], fresh = false) => {
    const now = view.get(), other = to.kind !== kind, where = other ? `${KIND_NAMES[to.kind]} › ${to.name}` : to.name;
    const away = other || (now.open !== id && shelved(data.get().prompts.filter((one) => one.kind === kind), narrowed(now)));
    const more = away ? [{ label: '查看', onClick: () => view.show(to.kind, id) }] : [];
    say(`已移到${fresh ? '新分类' : ''}「${where}」`, 'tag', label, steps, { more });
  };

  /** 换到 to；没换成的退回去，说为什么，回 false；换成了回撤销编号 */
  const place = async (prompt: Prompt, to: PromptCategory): Promise<{ undo: number | null } | false> => {
    const back = data.patch(prompt.id, { kind: to.kind, category: to.id, filed: true }), done = await api.move(prompt.id, to.id);
    if (done.ok) return done.value;
    back();
    return refuse('移动失败', done);
  };

  const create = async (kind: PromptKind, name: string, again?: () => void) => {
    const done = await api.addCategory(kind, name);
    if (!done.ok) return refuse('新建失败', done, again);
    const made = done.value.value;
    // 名单等一会儿才来：先排上，后面几步认得它
    data.shelve((was) => [...was.filter((one) => one.id !== made.id && !one.rest), made, ...was.filter((one) => one.rest)]);
    return { made, undo: done.value.undo };
  };

  return {
    async star({ id, starred, title }) {
      const back = data.patch(id, { starred: !starred }), done = await api.star(id, !starred), what = starred ? '取消标星' : '标星';
      if (!done.ok) return back(), void refuse(`${what}失败`, done);
      recordUndo({ label: `${what}${nameOf({ title })}`, items: [], steps: [done.value.undo] });
    },
    async retitle(prompt, title, again) {
      const back = data.patch(prompt.id, { title }), done = await api.retitle(prompt.id, title);
      if (!done.ok) return back(), refuse('修改失败', done, again);
      recordUndo({ label: `重命名${nameOf(prompt)}`, items: [], steps: [done.value.undo] });
      return true;
    },
    async move(prompt, to) {
      if (to.id === prompt.category) return;
      if (to.kind !== prompt.kind) await fold(prompt.id);
      const done = await place(prompt, to);
      if (done) moved(prompt, to, `移动${nameOf(prompt)}`, [done.undo]);
    },
    async moveToNew(prompt, name, again) {
      const added = await create(prompt.kind, name, again);
      if (!added) return false;
      const { made, undo } = added, label = `新建分类「${made.name}」`, done = await place(prompt, made);
      if (done) moved(prompt, made, `${label}并移入${nameOf(prompt)}`, [undo, done.undo], true);
      else recordUndo({ label, items: [], steps: [undo] });
      return true;
    },
    async pictures({ id }, what) {
      const got = await api.pictures(id);
      return got.ok ? got.value : (refuse(`${what}失败`, got), null);
    },
    swap(prompt, to, what) {
      const run = async () => {
        const done = await api.swap(prompt.id, to);
        if (!done.ok) return refuse(`${what}失败`, done);
        // 后台也会说一声，晚一点才到：先要来，小面板收起的那一下墙上已经是新的
        await data.renew([prompt.id]);
        if (done.value.undo !== null) recordUndo({ label: `${what}${nameOf(prompt)}`, items: [], steps: [done.value.undo] });
        return true;
      };
      // 前一张半路出了错，也不挡着后面的
      const mine = swapping.then(run, run);
      swapping = mine;
      return mine;
    },
    async remove(prompt) {
      const { id, trashed, item } = prompt, name = nameOf(prompt);
      if (trashed) {
        if (!(await askConfirm({ title: '彻底删除这条提示词？', detail: item === null ? GONE : `${GONE}${KEPT}` }))) return;
        await fold(id);
        const done = await api.purge([id]);
        if (!done.ok) refuse('删除失败', done);
        return;
      }
      // 正开着的：撤销时再打开它（这期间没去别处的）
      const was = view.get(), opened = was.open === id && !was.bin;
      await fold(id);
      const back = data.patch(id, { trashed: new Date() }), done = await api.trash([id], true);
      const reopen = () => {
        const now = view.get();
        if (opened && !now.bin && now.kind === was.kind && (now.kind === 'text' || now.open === null)) view.set({ open: id });
      };
      if (!done.ok) return back(), reopen(), void refuse(`移到${BIN}失败`, done);
      // 名单要等后台说一声才变：撤销的那一下先放回来，不然没有它，打不开
      const after = () => (data.patch(id, { trashed: null }), reopen());
      say(`已将${name}移到${BIN}`, 'trash', `移到${BIN}${name}`, [done.value.undo], { after });
    },
    async removeBundle({ name, prompts }) {
      const ids = prompts.map((one) => one.id), { open } = view.get(), what = nameOf({ title: name });
      if (typeof open === 'number' && ids.includes(open)) await fold(open);
      const back = data.patch(ids, { trashed: new Date() }), done = await api.trash(ids, true);
      if (!done.ok) return back(), void refuse(`移到${BIN}失败`, done);
      const after = () => void data.patch(ids, { trashed: null });
      say(`已将${what}的 ${countText(ids.length, ' ')} 条提示词移到${BIN}`, 'trash', `移到${BIN}${what}`, [done.value.undo], { after });
    },
    async putBack(prompt) {
      const name = nameOf(prompt);
      await fold(prompt.id);
      const back = data.patch(prompt.id, { trashed: null }), done = await api.trash([prompt.id], false);
      if (!done.ok) return back(), void refuse('放回失败', done);
      say(`已将${name}从${BIN}放回`, 'undo', `从${BIN}放回${name}`, [done.value.undo]);
    },
    async empty() {
      const count = data.get().trash.length;
      if (!count) return;
      const facts = [['将彻底删除', `${countText(count, ' ')} 条`] as const];
      if (!(await askConfirm({ title: `清空提示词的${BIN}？`, facts, detail: `${GONE}${KEPT}`, confirmLabel: `清空${BIN}` }))) return;
      const done = await api.purge('all');
      if (!done.ok) refuse('清空失败', done);
    },
    async addCategory(kind, name) {
      const added = await create(kind, name);
      if (!added) return null;
      recordUndo({ label: `新建分类「${name}」`, items: [], steps: [added.undo] });
      return added.made;
    },
    async renameCategory({ id }, name) {
      const back = data.shelve((was) => was.map((one) => (one.id === id ? { ...one, name } : one))), done = await api.renameCategory(id, name);
      if (done.ok) return true;
      back();
      return refuse('修改失败', done);
    },
    async removeCategory({ id, name }) {
      const done = await api.removeCategory(id);
      if (!done.ok) return void refuse('删除失败', done);
      const { value: inside, undo } = done.value;
      const went = inside.length ? `，其中 ${countText(inside.length, ' ')} 条移到「其他」` : '';
      say(`已删除分类「${name}」${went}`, 'trash', `删除分类「${name}」`, [undo]);
    },
  };
}

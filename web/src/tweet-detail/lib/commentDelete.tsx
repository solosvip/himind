// 删评论（第 11 张工单，规格用户故事 34、36；推文评论区 Replies 原来自己写的，Reddit这条线第 02 张挪出来，Reddit 帖子的评论也用）：
// 点了立即彻底删，不弹确认、不能撤销（提示条说「重新抓取时会跳过」）：顶上「仅保留作者本人」（Reddit 写「仅保留楼主」）一键删掉别人的；
// 每条悬停出垃圾桶删这一条；按住 ⌘ 点评论、或者「⋯」里的「选择多条删除」开始选，选着的时候点评论就是选上、再点取消
// （淡红底；用键盘是 Tab 到那一条按空格），按住 ⇧ 点是从上次点的那条连到这条（和列表一样，同一份 picking，待定第 41 张），
// 顶上换成「取消」「删除 N 条」，Esc 也是取消。删的那几条先收起来再从后台拿掉，没删成就放回来。
// 删掉一条以后回它的那几条放哪，两边不一样（推文挂到上一层，Reddit 照后台挪到最外层），由用的地方给（prune）。
import { useEffect, useMemo, useRef, useState, type MouseEvent, type ReactNode, type RefObject } from 'react';
import type { Comment, CommentPick } from '../../bridge';
import { animate, Button, layerOpen, openMenu, RowButton, tokenMs, tokenText } from '../../parts';
import { picking as selection, type Picked } from '../../shared';
import { commentIds } from './conversation';
import { TranslateAll } from './TranslateAll';
import { useStuck } from './useStuck';

export interface CommentDeleteOptions {
  comments: readonly Comment[];
  /** 删几条或者只留作者本人的；回删成没有（没删成的原因外面已经说了） */
  onDelete(pick: CommentPick): Promise<boolean>;
  /** 删掉的那几条拿掉以后剩下的（后台回新的详情之前先这样画） */
  prune(comments: readonly Comment[], gone: ReadonlySet<string>): Comment[];
  /** 删的时候收起来的是哪一块（只收这一条自己，回它的照留的不跟着收） */
  row(id: string): string;
}

export interface CommentDelete {
  /** 拿掉删了的以后要画的 */
  shown: Comment[];
  box: RefObject<HTMLElement | null>;
  picking: boolean;
  picked: ReadonlySet<string>;
  /** 选着的、还在的，照评论区里的先后 */
  chosen: string[];
  busy: boolean;
  /** 别人的评论（「仅保留作者本人」会删的） */
  others: string[];
  toggle(id: string): void;
  stopPicking(): void;
  remove(pick: CommentPick, which: readonly string[], picked?: boolean): Promise<void>;
  /** 点评论那一下先到这里：选着的时候、按着 ⌘ 时是选这一条 */
  pickOnClick(id: string): (event: MouseEvent<HTMLElement>) => void;
  /** 「⋯」：选择多条删除 */
  more(button: HTMLElement): void;
}

export function useCommentDelete({ comments, onDelete, prune, row }: CommentDeleteOptions): CommentDelete {
  // 删掉的先在这里拿掉（后台回新的详情之前）
  const [gone, setGone] = useState<ReadonlySet<string>>(() => new Set());
  const shown = useMemo(() => prune(comments, gone), [comments, gone, prune]);
  const ids = useMemo(() => commentIds(shown), [shown]);
  const [picking, setPicking] = useState(false);
  const [pickedOnes, setPicked] = useState<Picked<string>>(selection.NOTHING);
  const picked = useMemo(() => new Set(pickedOnes.ids), [pickedOnes]);
  /** 正在删的（还没收完）：同一条不再删一遍；别的照样能删（连着删两条，第二下不被前一条挡住） */
  const deleting = useRef(new Set<string>());
  const [working, setWorking] = useState(0);
  const box = useRef<HTMLElement>(null);

  const stopPicking = () => {
    setPicking(false);
    setPicked(selection.NOTHING);
  };
  // 选着的时候 Esc 是取消选（先于窗口的 Esc：不关详情）；开着菜单、对话框时让它们先收
  useEffect(() => {
    if (!picking) return;
    const key = (event: KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented || layerOpen()) return;
      event.preventDefault();
      setPicking(false);
      setPicked(selection.NOTHING);
    };
    window.addEventListener('keydown', key, true);
    return () => window.removeEventListener('keydown', key, true);
  }, [picking]);
  const toggle = (id: string) => setPicked((was) => selection.toggle(was, id, ids.all));
  const range = (id: string) => setPicked((was) => selection.range(was, id, ids.all));

  // 先把那几条收起来（高度、透明度一起到 0），同时让后台删；删成了等收完从眼前拿掉；没删成马上放回来（和「没删成」的提示条一起，不等收完）
  // 选着删的（「删除 N 条」）删完不再选；别的删完不碰选的状态（一条还在收起时开始选，它收完不把选清掉）
  const remove = async (pick: CommentPick, which: readonly string[], picked = false) => {
    if (which.length === 0 || which.some((id) => deleting.current.has(id))) return;
    for (const id of which) deleting.current.add(id);
    setWorking((n) => n + 1);
    const finish = () => {
      for (const id of which) deleting.current.delete(id);
      setWorking((n) => n - 1);
    };
    const rows = which.flatMap((id) => [...(box.current?.querySelectorAll<HTMLElement>(row(id)) ?? [])]);
    const timing = { duration: tokenMs('--t-control'), easing: tokenText('--ease-out'), fill: 'forwards' as const };
    const folding = rows.map((one) => {
      const { paddingTop, paddingBottom } = getComputedStyle(one);
      const from = { opacity: 1, height: `${one.offsetHeight}px`, paddingTop, paddingBottom, boxSizing: 'border-box', overflow: 'hidden' };
      return animate(one, [from, { ...from, opacity: 0, height: '0px', paddingTop: '0px', paddingBottom: '0px' }], timing);
    });
    const done = await onDelete(pick);
    if (!done) {
      folding.forEach((one) => one.cancel());
      finish();
      return;
    }
    // 删成了：收完，这几行下一次就不画了
    await Promise.all(folding.map((one) => one.finished.catch(() => undefined)));
    setGone((was) => new Set([...was, ...which]));
    if (picked) stopPicking();
    finish();
  };

  const pickOnClick = (id: string) => (event: MouseEvent<HTMLElement>) => {
    if (!picking && !event.metaKey) return;
    // 选着的时候点哪里都是选这一条：不打开正文里的链接、图片
    event.preventDefault();
    event.stopPropagation();
    if (!picking) setPicking(true);
    if (event.shiftKey) {
      // ⇧ 点本来会从上次按下的地方选上一片字
      window.getSelection()?.removeAllRanges();
      range(id);
    } else toggle(id);
  };

  const more = (button: HTMLElement) =>
    openMenu(button, [{ label: '选择多条删除', icon: 'checkCircle', shortcut: '⌘ 点选', onSelect: () => setPicking(true) }], { align: 'end' });

  return {
    shown,
    box,
    picking,
    picked,
    chosen: ids.all.filter((id) => picked.has(id)),
    busy: working > 0,
    others: ids.others,
    toggle,
    stopPicking,
    remove,
    pickOnClick,
    more,
  };
}

/** 评论区那一块（评论不搜，待定第 44 张，从搜索结果点开时也不标黄）：顶上一条「评论区 共 N 条」往下滚时停在工具栏下面，
 *  右边选着时「取消」「删除 N 条」，平时「全部翻译」（有外文评论、翻过评论才有，TranslateAll.tsx）、「仅保留作者本人」（keep 是这颗按钮的字；有别人的才有）
 *  和「⋯」；一条都没有写「没有评论」 */
export function CommentsSection({ del, total, keep, children }: { del: CommentDelete; total: number; keep: string; children: ReactNode }) {
  const { picking, chosen, busy, others } = del;
  const { mark, stuck } = useStuck();
  return (
    <section ref={del.box} className="replies" aria-label="评论区" data-picking={picking ? '' : undefined} data-no-hits="">
      <div ref={mark} aria-hidden />
      <div className="replies-bar" data-stuck={stuck ? '' : undefined}>
        <h2 className="replies-t">评论区</h2>
        {picking ? <span className="replies-n">点按要删除的评论</span> : total > 0 && <span className="replies-n">共 {total} 条</span>}
        <span className="replies-acts">
          {picking ? (
            <>
              <Button size="sm" onClick={del.stopPicking}>
                取消
              </Button>
              <Button size="sm" variant="danger" disabled={chosen.length === 0} busy={busy} onClick={() => void del.remove({ comments: chosen }, chosen, true)}>
                {chosen.length ? `删除 ${chosen.length} 条` : '删除'}
              </Button>
            </>
          ) : (
            total > 0 && (
              <>
                <TranslateAll />
                {others.length > 0 && (
                  <Button variant="plain" busy={busy} data-tip="删除其他人的全部评论" onClick={() => void del.remove({ keep: 'author' }, others)}>
                    {keep}
                  </Button>
                )}
                <RowButton className="replies-more" icon="more" label="评论区的更多操作" onClick={(event) => del.more(event.currentTarget)} />
              </>
            )
          )}
        </span>
      </div>
      {children}
      {total === 0 && <p className="replies-empty">没有评论</p>}
    </section>
  );
}

/** 每条悬停出的垃圾桶：删这一条 */
export function DeleteOne({ del, id }: { del: CommentDelete; id: string }) {
  if (del.picking) return null;
  return <RowButton className="reply-delete" icon="trash" label="删除这条评论" onClick={() => void del.remove({ comments: [id] }, [id])} />;
}

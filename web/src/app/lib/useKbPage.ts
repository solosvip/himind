// 知识库那一页（第 34 张工单）：列哪些条目、右边开着哪一条（nav 的 detail 在这一页是条目的编号，App 照它找出 open 交进来）；
// 第一次来打开第一条（和收藏的列表一样，放不下两栏就不开）；↑↓ J K 换着看（开着时旧的淡出、新的淡入，useDetailMotion 的 swap），
// 空格开关、↩ 打开、O 回到原文、⌘C 复制条目路径；开着的那一条没了（撤销了刚才的入库）就关上（名单里一时没有先再要一回，见下面 missing）。
// 回到原文：到那条收藏所在的来源（在废纸篓里的到废纸篓）打开它、滚到它，和 ⌘K 打开一条一样（useBrowse 的 reach）；从内容里点过去的，工具栏有「‹」。
import { useLayoutEffect, useRef } from 'react';
import type { KbEntry, Shell } from '../../bridge';
import { entriesOf, type KbStore } from '../../kb';
import { navGo, navOpen, pageKey, TRASH, type NavState, type Page } from '../../nav';
import { showToast } from '../../parts';
import { isStep, type ListKey } from './listKeys';

interface Motion {
  place(): void;
  swap(dir: number): void;
}

export interface KbPage {
  entries: KbEntry[];
  /** 点一条：开着的换成它 */
  choose(entry: KbEntry): void;
  listKey(key: ListKey): void;
  /** 回到原文（那条收藏的编号） */
  toSource(item: number): void;
}

interface KbPageArgs {
  shell: Shell;
  on: boolean;
  kb: KbStore;
  nav: NavState;
  /** 右边开着的那一条 */
  open: KbEntry | null;
  splitFits: boolean;
  motion: Motion;
  close(): void;
  reach(page: string, id: number): void;
}

export function useKbPage({ shell, on, kb, nav, open, splitFits, motion, close, reach }: KbPageArgs): KbPage {
  const entries = on ? entriesOf(kb.kb, nav.page) : [];
  const ready = on && kb.kb !== null;
  const first = entries[0]?.id ?? null;
  // 要开的那一条名单里没有：先再要一回名单（刚入库就点「查看」，后台说「知识库变了」的那一下还没到），
  // 新名单到了还是没有才算真没了（撤销了刚才的入库），关上。不这样等，机器慢时刚入库的那一条一打开就被关掉
  const missing = ready && nav.detail !== null && open === null ? nav.detail : null;
  const waited = useRef<{ id: number; kb: unknown } | null>(null);

  useLayoutEffect(() => {
    if (!ready || !nav.fresh) return;
    if (first !== null && splitFits) {
      motion.place();
      navOpen(first);
    } else navOpen(null);
  }, [ready, nav.fresh, first, splitFits, motion]);
  useLayoutEffect(() => {
    if (missing === null) {
      waited.current = null;
      return;
    }
    if (waited.current?.id !== missing) {
      waited.current = { id: missing, kb: kb.kb };
      kb.reload();
    } else if (waited.current.kb !== kb.kb) navOpen(null);
  }, [missing, kb]);

  const show = (id: number, dir: number) => {
    if (open && open.id !== id) motion.swap(dir);
    navOpen(id);
    document.querySelector(`.kb-row[data-id="${id}"]`)?.scrollIntoView({ block: 'nearest' });
  };
  const toSource = (item: number) =>
    void shell.lookup([item]).then((result) => {
      const one = result.ok ? result.value[0] : undefined;
      if (!one) return showToast(result.ok ? '原收藏已不存在' : result.message, { icon: 'alert' });
      const page: Page = { source: one.source, path: one.trashed ? [TRASH] : [] };
      reach(pageKey(page), one.id);
      navGo(page);
    });
  const copy = (entry: KbEntry) =>
    void shell.kb.entry(entry.id).then((result) => {
      if (!result.ok) return showToast(result.message, { icon: 'alert' });
      shell.copyText(result.value.path);
      showToast('已复制条目路径，可粘贴给 AI 读取', { icon: 'copy' });
    });
  const at = open ? entries.findIndex((one) => one.id === open.id) : -1;
  return {
    entries,
    choose: (entry) => show(entry.id, at < 0 ? 0 : Math.sign(entries.indexOf(entry) - at)),
    toSource,
    listKey(key) {
      if (isStep(key)) {
        const dir = key === 'next' || key === 'down' ? 1 : -1;
        const next = entries[at < 0 ? (dir > 0 ? 0 : entries.length - 1) : at + dir];
        if (next) show(next.id, dir);
      } else if (key === 'toggle' && open) close();
      else if ((key === 'toggle' || key === 'open') && !open && first !== null) show(first, 0);
      else if (key === 'original' && open?.source?.item) toSource(open.source.item);
      else if (key === 'copy' && open) copy(open);
    },
  };
}

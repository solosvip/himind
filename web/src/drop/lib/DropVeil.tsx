// 拖文件进窗口（第 1 段第 33 张工单，照新原型 收文件.js；电脑上的文件第 01 张接上正式版）：拖着文件进窗口时整个窗口蒙一层，
// 中间说松手会收到哪（照现在能收哪几种写）；离开窗口、松手就收起。页面里自己拖起来的东西（行、图片、文字）不算。
// 正式版松手由外框在系统那层接走（app/Sources/Shell/DropWebView.swift），网页里收不到松手；检查里的假外框照网页收到的收。
// 收的进度和结果（adding、added）也在这里听（adding.ts）。
import { useEffect, useRef, useState } from 'react';
import type { LocalKind, Shell, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { mdSummary } from '../../markdown';
import { reachItem } from '../../nav';
import { showToast } from '../../parts';
import { heardAdded, heardAdding } from './adding';
import { veilNote } from './dropText';
import './dropVeil.css';

export interface DropVeilProps {
  shell: WindowShell;
  /** 先说好「到了那一页、数据到了就开这一条」（useBrowse 的 reach） */
  reach(page: string, id: number): void;
}

/** 交给假外框收（MD 先按 Obsidian 的写法取一句摘要）。松手到了网页里、外框却没接走的（从别的程序拖来的不是磁盘上的文件）说一声怎么收 */
async function take(shell: Shell, files: File[]) {
  const list = await Promise.all(files.map(async (file) => (/\.(md|markdown)$/i.test(file.name) ? { file, summary: mdSummary(await file.text()) } : { file })));
  if (!shell.takeFiles(list)) showToast('只能添加电脑上的文件：请从访达拖入，或使用菜单「文件 › 添加文件」', { icon: 'info' });
}

/** 现在能收哪几种；问不到（后台没开）是空的，后台回来了再问 */
function useKinds(shell: Shell) {
  const [kinds, setKinds] = useState<LocalKind[]>([]);
  useEffect(() => {
    let alive = true;
    let lost = false;
    const ask = () => void shell.localKinds().then((result) => alive && result.ok && setKinds(result.value));
    ask();
    // 后台断过又回来才再问（刚打开时订阅会马上告诉一遍「在」，不能因此问两回）
    const off = shell.subscribe((event) => {
      if (event.type !== 'agent') return;
      if (event.online && lost) ask();
      lost = !event.online;
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell]);
  return kinds;
}

export function DropVeil({ shell, reach }: DropVeilProps) {
  const kinds = useKinds(shell);
  const enabled = kinds.length > 0;
  const [on, setOn] = useState(false);
  const go = useRef(reach);
  go.current = reach;
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'adding') {
          setOn(false);
          heardAdding(event);
        }
        if (event.type === 'added') {
          setOn(false);
          const said = (studies: boolean) => heardAdded(event, (source, id) => reachItem(go.current, source, id), shell, studies);
          // 有新收的才问一句会不会自己读进知识树；问不到就照不读的说
          if (!event.added.length) said(false);
          else void shell.knowledge.directions().then((result) => said(result.ok && result.value.studies));
        }
      }),
    [shell],
  );
  useEffect(() => {
    if (!enabled) return;
    // 进进出出窗口里的各个元素时 dragenter、dragleave 成对来：数到 0 才算离开了窗口，蒙层不闪
    let depth = 0;
    let inner = false;
    const files = (event: DragEvent) => !inner && Boolean(event.dataTransfer?.types.includes('Files'));
    // 页面里拖行、拖分类时拦下了浏览器自己的拖（useItemDrag）：那一下没拖起来，也就没有 dragend，不能算
    const start = (event: DragEvent) => (inner = !event.defaultPrevented);
    const end = () => (inner = false);
    const enter = (event: DragEvent) => {
      if (!files(event)) return;
      event.preventDefault();
      if (depth++ === 0) setOn(true);
    };
    const leave = (event: DragEvent) => {
      if (!files(event)) return;
      if (--depth <= 0) {
        depth = 0;
        setOn(false);
      }
    };
    const over = (event: DragEvent) => {
      if (!files(event)) return;
      event.preventDefault();
      if (event.dataTransfer) event.dataTransfer.dropEffect = 'copy';
    };
    const drop = (event: DragEvent) => {
      if (!files(event)) return;
      event.preventDefault();
      depth = 0;
      setOn(false);
      const dropped = [...(event.dataTransfer?.files ?? [])];
      if (dropped.length) void take(shell, dropped);
    };
    window.addEventListener('dragstart', start);
    window.addEventListener('dragend', end);
    // 拖着的那个元素半路没了，也收不到 dragend：又按下了，前面那一回就是完了
    window.addEventListener('pointerdown', end, true);
    window.addEventListener('dragenter', enter);
    window.addEventListener('dragleave', leave);
    window.addEventListener('dragover', over);
    window.addEventListener('drop', drop);
    return () => {
      window.removeEventListener('dragstart', start);
      window.removeEventListener('dragend', end);
      window.removeEventListener('pointerdown', end, true);
      window.removeEventListener('dragenter', enter);
      window.removeEventListener('dragleave', leave);
      window.removeEventListener('dragover', over);
      window.removeEventListener('drop', drop);
      setOn(false);
    };
  }, [enabled, shell]);
  if (!enabled) return null;
  return (
    <div className="drop-veil" data-on={on || undefined} aria-hidden="true">
      <div className="drop-card">
        <span className="drop-icon">
          <Icon name="download" size="xl" />
        </span>
        <div className="drop-title">松开即可添加到 himind</div>
        <div className="drop-note">{veilNote(kinds)}</div>
      </div>
    </div>
  );
}

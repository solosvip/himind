// 知识库的详情那一栏（第 34 张工单，新原型 知识库.js 的 detailTitle、detailActions、detailMore）：左上「关闭」「铺满窗口阅读」，
// 标题是条目类型的图标和分类；右边目录、复制条目路径给 AI、回到原文（从收藏来的才有）、「更多」（让 AI 按最新原文重新编译、在访达中显示）。
// 下面是这一条（kb 模块的 KbEntryView）。画在详情那一栏里（DetailPane 开着的是知识库的条目时画它）；开关、滑进滑出、换一条的动效和收藏的详情是同一套（useDetailMotion）。
// 「更多」里的两项要等第 4 段接上知识库的文件才真做，现在说一声会做什么。
import type { Kb, KbEntry, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { KbEntryView, typeIcon, useKbEntry } from '../../kb';
import { Capsule, CapButton, EmptyState, openMenu, showToast } from '../../parts';
import { useKeyText } from '../../shortcuts';
import { TocButton } from '../../toc';
import type { Layout } from './layout';
import { Pane } from './Pane';

/** 详情那一栏要画的是知识库的条目（不是收藏） */
export const isEntry = (shown: { id: number }): shown is KbEntry => 'abstract' in shown && 'dir' in shown;

/** 知识库的条目在详情那一栏里要的（DetailPane 转交） */
export interface KbDetailLinks {
  kb: Kb | null;
  /** 回到原文：那条收藏的编号 */
  onSource(item: number): void;
  onOpenEntry(id: number): void;
}

export interface KbEntryPaneProps extends KbDetailLinks {
  shell: Shell;
  shown: KbEntry;
  mode: Layout['mode'];
  canFull: boolean;
  onClose(): void;
  onToggleFull(): void;
}

export function KbEntryPane({ shell, kb, shown, mode, canFull, onClose, onToggleFull, onSource, onOpenEntry }: KbEntryPaneProps) {
  const key = useKeyText();
  const state = useKbEntry(shell, shown.id);
  const full = state.phase === 'ready' ? state.entry : null;
  const source = shown.source?.item ?? null;
  const more = (button: HTMLElement) =>
    openMenu(
      button,
      [
        { label: '按最新原文重新编译', icon: 'spark', onSelect: () => showToast('AI 将按最新原文重新编译此条目', { icon: 'spark' }) },
        { label: '在访达中显示', icon: 'folder', onSelect: () => showToast('将在访达中打开条目所在的文件夹', { icon: 'folder' }) },
      ],
      { align: 'end' },
    );
  return (
    <Pane
      className="detail-body"
      left={
        <Capsule>
          <CapButton icon="close" label="关闭" shortcut={mode === 'full' ? undefined : 'Esc'} onClick={onClose} />
          {canFull && (
            <CapButton
              className="cap-full"
              icon={mode === 'full' ? 'shrink' : 'expand'}
              label={mode === 'full' ? '恢复分栏' : '铺满窗口阅读'}
              shortcut={mode === 'full' ? 'Esc' : key('toggleFull')}
              onClick={onToggleFull}
            />
          )}
        </Capsule>
      }
      title={
        <>
          <Icon name={typeIcon(shown.type)} size="md" />
          <span className="tb-h-name">{shown.dir}</span>
        </>
      }
      right={
        <Capsule>
          <TocButton />
          <CapButton
            icon="copy"
            label="复制条目路径给 AI"
            shortcut={key('copy')}
            data-act="copy"
            disabled={!full}
            onClick={() => {
              if (!full) return;
              shell.copyText(full.path);
              showToast('已复制条目路径，可粘贴给 AI 读取', { icon: 'copy' });
            }}
          />
          {source !== null && <CapButton icon="link" label="回到原文" data-act="source" onClick={() => onSource(source)} />}
          <CapButton icon="more" label="更多" onClick={(event) => more(event.currentTarget)} />
        </Capsule>
      }
    >
      {full ? (
        <KbEntryView shell={shell} entry={full} kb={kb} onSource={onSource} onOpenEntry={onOpenEntry} />
      ) : state.phase === 'failed' ? (
        <EmptyState icon="alert" title="无法打开此条目" note={state.message} />
      ) : null}
    </Pane>
  );
}

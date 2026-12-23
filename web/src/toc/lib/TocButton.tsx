// 工具栏的目录按钮（照新原型 目录.js 的 button）：放得下左边那一栏时收起、展开它（正文不动，亮着＝那一栏开着，换一篇也记着）；
// 放不下时弹出一个小目录，点一节先关掉它再滑过去。
import { CapButton, closeFloat, openPanel } from '../../parts';
import { TocList } from './TocList';
import { tocStore, useToc } from './tocStore';

/** 目录照正文那一篇登记的列（TocLayout）；没有在看的长文时不画 */
export function TocButton() {
  const toc = useToc();
  if (!toc.items.length) return null;
  return (
    <CapButton
      icon="toc"
      label="目录"
      className="toc-button"
      pressed={toc.wide ? toc.shown : undefined}
      onClick={(event) => {
        if (tocStore.get().wide) return tocStore.toggle();
        const at = event.currentTarget;
        openPanel(at, () => <PopList />, { align: 'end', label: '目录' });
      }}
    />
  );
}

function PopList() {
  const toc = useToc();
  return (
    <div className="toc-pop">
      <TocList items={toc.items} current={toc.current} onPick={() => closeFloat()} />
    </div>
  );
}

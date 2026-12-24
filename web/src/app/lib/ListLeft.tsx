// 列表那一栏工具栏的左边（从 App.tsx 拆出来，第 34 张工单）：侧栏收着时的「显示侧栏」；从内容里点进来的（作者、分类、回到原文）才有「‹」，
// 从侧栏切过来的没有（侧栏是最上一层），⌘[ 照样能退；设置里侧栏开着时「返回」在侧栏顶上，收着时挪到这里（2026-11-18 用户定）。
import type { NavState, Page } from '../../nav';
import { navBack, navLeaveSettings } from '../../nav';
import { Capsule, CapButton } from '../../parts';
import { useKeyText } from '../../shortcuts';

export function ListLeft({ nav, settings, titleOf, onSidebar }: { nav: NavState; settings: boolean; titleOf(page: Page): string; onSidebar(): void }) {
  const key = useKeyText();
  return (
    <>
      <div className="tb-sbback">
        <Capsule>
          <CapButton icon="sidebar" label="显示侧栏" shortcut={key('toggleSidebar')} onClick={onSidebar} />
        </Capsule>
      </div>
      {nav.deep && nav.backTo && (
        <Capsule>
          <CapButton icon="back" label={`返回 ${nav.trail?.from.name ?? titleOf(nav.backTo)}`} shortcut={key('back')} onClick={() => navBack()} />
        </Capsule>
      )}
      {settings && (
        <div className="tb-setback">
          <Capsule>
            <CapButton icon="back" label={nav.backTo ? `返回 ${titleOf(nav.backTo)}` : '返回'} shortcut={key('back')} onClick={() => navLeaveSettings()} />
          </Capsule>
        </div>
      )}
    </>
  );
}

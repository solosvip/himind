// 知识库那一页侧栏的下半截：知识树、最近更新、待归类三行不跟着滚；下面是主干。
import { useEffect, useRef } from 'react';
import type { WindowShell } from '../../bridge';
import { useTopicIf, useTree } from '../../knowledge';
import { DirectionRows, useDirectionAt } from '../../library';
import { kbPage, navGo, topicAt, type Page } from '../../nav';
import { Icon } from '../../icons';
import { NavRow, tokenMs } from '../../parts';
import { settingsTab } from '../../settings';
import { openNodeMenu } from '../../topic-page';
import { useRemembered } from './remembered';
import { reveal } from './reveal';
import { aboveOf } from './trunkPath';
import { TrunkTree } from './TrunkTree';
import './knowledgeScope.css';

export function KnowledgeScope({ shell, page }: { shell: WindowShell; page: Page }) {
  const { tree } = useTree(shell);
  // 主干展开过哪些、哪一组整组收起了
  const folds = useRemembered('himind.kb.open');
  const shut = useRemembered('himind.kb.shut');
  const value = tree.phase === 'ready' ? tree.value : null;
  const at = page.path[0] ?? '';
  // 左栏跟着走：分支页是它自己，主题页、从它点进去看的原文是主题挂着的那一层；展开到那一层，那一行标成当前
  const topic = useTopicIf(shell, topicAt(page.path));
  const here = at === 'node' ? page.path[1] : topic?.phase === 'ready' ? topic.value.path.at(-1)?.id : undefined;
  const followed = useRef('');
  useEffect(() => {
    // 只在换了地方时展开：人收起来以后不再替他打开
    if (!here || !value || followed.current === here) return;
    followed.current = here;
    folds.open(aboveOf(value.trunks, here));
  }, [here, value, folds]);
  // 列表页、条目页在哪个拆解方向上
  const direction = useDirectionAt(shell, page);
  const scope = useRef<HTMLDivElement>(null);
  // 走到哪，那一行就滚到看得见的地方：等主干画出来、上面那几层展开完
  const drawn = value !== null;
  useEffect(() => {
    if (!drawn || (!here && !direction)) return;
    let wait = 0;
    // 读令牌会逼浏览器当场把整扇窗口的样式算完：等到画这一帧时再读，反正那时要算
    const frame = requestAnimationFrame(() => {
      wait = window.setTimeout(() => {
        const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
        if (row) reveal(row);
      }, tokenMs('--t-control') * 1.5);
    });
    return () => {
      cancelAnimationFrame(frame);
      clearTimeout(wait);
    };
  }, [drawn, here, direction]);
  const row = (path: string, icon: 'ginkgo' | 'clock' | 'inbox', label: string, count?: number) => (
    <NavRow
      icon={icon}
      label={label}
      count={count || undefined}
      selected={at === path}
      data-kb-row={path || 'tree'}
      onClick={() => navGo(kbPage(path ? [path] : []), { root: true })}
    />
  );
  return (
    <>
      <div className="sb-fix">
        {row('', 'ginkgo', '知识树', value?.totals.topics)}
        {/* 右边写近七天更新了几个 */}
        {row('recent', 'clock', '最近更新', value?.totals.recent)}
        {row('waiting', 'inbox', '待归类', value?.waiting)}
      </div>
      <div className="sb-scope" data-drop-scroll="" ref={scope}>
        {value && value.trunks.length > 0 && (
          <>
            <button type="button" className="sb-sec sb-sec-cat sb-pack part-focus" aria-expanded={!shut.has('trunks')} onClick={() => shut.toggle('trunks')}>
              <span>主干</span>
              <Icon name="chevronR" size="sm" />
            </button>
            <div className="sb-kids" data-open={!shut.has('trunks') || undefined}>
              <div inert={shut.has('trunks')}>
                <TrunkTree trunks={value.trunks} here={here} folds={folds} onMenu={(node, event) => openNodeMenu(shell, node, event)} />
              </div>
            </div>
          </>
        )}
        <button type="button" className="sb-sec sb-sec-cat sb-pack part-focus" aria-expanded={!shut.has('library')} onClick={() => shut.toggle('library')}>
          <span>知识库</span>
          <Icon name="chevronR" size="sm" />
        </button>
        <div className="sb-kids" data-open={!shut.has('library') || undefined}>
          <div inert={shut.has('library')}>
            <DirectionRows shell={shell} at={direction} />
            <NavRow icon="sliders" label="管理拆解方向" data-kb-manage="" onClick={() => navGo(settingsTab('知识库'), { root: true })} />
          </div>
        </div>
      </div>
    </>
  );
}

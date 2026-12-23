// 设置「外观」（第 1 段第 37 张工单，照新原型 设置.js 的 look）：窗口铺哪种纸、纸透不透。
// - 纸：一排纸样，点了整个窗口马上换（以前上面还有一块预览，窗口自己就是预览，待定第 62 张去掉了）。
//   纸样是一组单选：←→ 换一种、Tab 进出这一组（像 Mac 的单选按钮）。
// - 不透明度：调的是现在这一种纸，每种纸各记各的；最透 75%（再透纸上的小字就看不清，见 paper 模块）。
// 以前还有「菜单栏」一组（显示不显示后台的图标）：待定 33 去掉了菜单栏图标，后台不露面、用户关不掉。
// 改了马上生效、存进后台，没有「保存」按钮；没存上退回原来那样，写着为什么（纸在 paper 模块里存）。
// - 公众号列表：不放封面还是封面占满一栏（WechatLookGroup.tsx，2026-12-05 用户要的）。
import { useRef, type CSSProperties, type KeyboardEvent } from 'react';
import { alphaOf, choosePaper, commitAlpha, dragAlpha, MAX_ALPHA, MIN_ALPHA, paperById, paperLayer, PAPERS, usePaperState } from '../../paper';
import { Slider } from '../../parts';
import { Group, Row } from './Group';
import { WechatLookGroup } from './WechatLookGroup';

export function AppearanceTab() {
  return (
    <>
      <PaperGroups />
      <WechatLookGroup />
    </>
  );
}

function PaperGroups() {
  const { paper: id, alphas, loaded, problem } = usePaperState();
  const paper = paperById(id);
  const alpha = alphaOf(paper, alphas);
  const picks = useRef<(HTMLButtonElement | null)[]>([]);
  const at = PAPERS.findIndex((one) => one.id === paper.id);
  const step = (event: KeyboardEvent, by: number) => {
    event.preventDefault();
    const next = (at + by + PAPERS.length) % PAPERS.length;
    choosePaper(PAPERS[next]!.id);
    picks.current[next]?.focus();
  };
  return (
    <>
      <Group title="窗口背景" note="仅改变窗口的底色，不影响文字和按钮。每种纸的不透明度分别保存。" warn={problem ?? undefined} data-group="纸">
        <Row label="纸" desc="整个窗口的底色" data-row="纸">
          <div className="set-papers" role="radiogroup" aria-label="纸">
            {PAPERS.map((one, i) => {
              const on = one.id === paper.id;
              return (
                <button
                  key={one.id}
                  ref={(el) => void (picks.current[i] = el)}
                  type="button"
                  className="set-paper part-focus"
                  role="radio"
                  aria-checked={on}
                  tabIndex={on ? 0 : -1}
                  disabled={!loaded}
                  data-paper={one.id}
                  onClick={() => choosePaper(one.id)}
                  onKeyDown={(event) => {
                    if (event.key === 'ArrowRight' || event.key === 'ArrowDown') step(event, 1);
                    if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') step(event, -1);
                  }}
                >
                  <i style={{ '--demo-paper': paperLayer(one, alphaOf(one, alphas)) } as CSSProperties} />
                  {one.name}
                </button>
              );
            })}
          </div>
        </Row>
        <Row label="不透明度" desc="向左拖动，透出窗口后面的桌面" data-row="不透明度">
          <span className="set-num" aria-hidden="true">
            {`${alpha}%`}
          </span>
        </Row>
        <div className="set-slider">
          <Slider
            label={`${paper.name}的不透明度`}
            value={alpha}
            min={MIN_ALPHA}
            max={MAX_ALPHA}
            valueText={`${alpha}%`}
            startLabel={`${MIN_ALPHA}% · 最透明`}
            endLabel={`${MAX_ALPHA}% · 不透明`}
            disabled={!loaded}
            onInput={(value) => dragAlpha(paper.id, value)}
            onCommit={(value) => commitAlpha(paper.id, value)}
          />
        </div>
      </Group>
    </>
  );
}

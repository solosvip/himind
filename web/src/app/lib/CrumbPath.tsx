// 工具栏的标题写成一条路：知识树 › 主干 › 分支，前面几层点一下回到那一层。
// 放不下时前面几层收成一颗「…」，点开从上到下列着它们；最后两层尽量写全，还放不下才截字。
import { Fragment, useLayoutEffect, useRef, useState, type MouseEvent } from 'react';
import { Icon } from '../../icons';
import { openMenu } from '../../parts';
import { foldOf, type CrumbSizes } from './crumbFold';
import './knowledgeCrumbs.css';

export interface CrumbStep {
  id: string;
  name: string;
  /** 没有的是现在这一页，点不动 */
  onGo?: () => void;
}

const Arrow = () => <Icon name="chevronR" size="sm" />;

export function CrumbPath({ steps }: { steps: readonly CrumbStep[] }) {
  const root = useRef<HTMLSpanElement>(null);
  const names = steps.map((step) => step.name).join('\n');
  const [sizes, setSizes] = useState<(CrumbSizes & { names: string }) | null>(null);
  const [room, setRoom] = useState(Infinity);
  // 换了一条路：先全摊开、连「…」一起画，量好了当场再收，画面上看不到这一下。宽窄取了整，多留 1 像素
  const measuring = sizes?.names !== names;
  useLayoutEffect(() => {
    if (!measuring) return;
    const all = [...root.current!.querySelectorAll<HTMLElement>('[data-step]')], last = all.at(-1);
    const starts = all.map((one) => one.offsetLeft), more = root.current!.querySelector<HTMLElement>('.tb-crumb-more')!;
    setSizes({ names, starts, end: last ? last.offsetLeft + last.offsetWidth + 1 : 0, more: (starts[0] ?? 0) - more.offsetLeft });
  });
  useLayoutEffect(() => {
    const at = root.current!, look = () => setRoom(at.clientWidth);
    look();
    const watch = new ResizeObserver(look);
    watch.observe(at);
    return () => watch.disconnect();
  }, []);

  const fold = measuring ? 0 : foldOf(sizes!, room);
  const unfold = (event: MouseEvent<HTMLButtonElement>) =>
    openMenu(event.currentTarget, steps.slice(0, fold).map(({ name, onGo }) => ({ label: name, onSelect: () => onGo?.() })));
  return (
    <span className="tb-crumb" ref={root} data-measuring={measuring || undefined}>
      {(measuring || fold > 0) && (
        <>
          <button type="button" className="tb-crumb-more part-focus" aria-label="上面几层" aria-haspopup="menu" onClick={unfold}>
            <Icon name="more" size="sm" />
          </button>
          <Arrow />
        </>
      )}
      {steps.slice(fold).map(({ id, name, onGo }, i) => (
        <Fragment key={id}>
          {i > 0 && <Arrow />}
          {onGo ? (
            <button type="button" className="part-focus" data-step onClick={onGo}>{name}</button>
          ) : (
            <span aria-current="page" data-step>{name}</span>
          )}
        </Fragment>
      ))}
    </span>
  );
}

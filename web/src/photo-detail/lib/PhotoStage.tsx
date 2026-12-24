// 图片页放大看（图片页第 01 张，照原型「一行行对齐」的点开）：盖在列表那一栏上的一层，图从墙上那一格长大，缩回那一格。
// 工具栏和最底下那一条是详情那一栏的（app 的 DetailPane），这里只有图。
// - 点图、点图外面的空处都是缩回去；Esc、空格、回车、↑↓、← → 是窗口那一级认的键，外壳叫 onTurn、onClose 和这里的 scroll、bump。
// - 左右两颗圆钮鼠标到了图的左边、右边才浮出来；两指横划一次翻一张（特别扁的那种在图上横划是看图）。
// - 前后几张的原件先备好，翻的时候不等。右键是这一条的菜单，图上多「导出图片」。
import { useEffect, useImperativeHandle, useLayoutEffect, useRef, useState, type CSSProperties, type MouseEvent, type PointerEvent, type Ref } from 'react';
import { localOriginal, type Item, type Shell } from '../../bridge';
import { Icon } from '../../icons';
import { photoName, setPhotosAway } from '../../item-list';
import type { Rect } from '../../long-list';
import { reducedMotion, tokenMs, tokenPx, type MenuEntry } from '../../parts';
import { flipSwipe } from '../../shared';
import { imageFileRows } from '../../viewer';
import { bump } from './flight';
import { follow, NONE, without, type Held } from './layers';
import { PhotoBig } from './PhotoBig';
import './photoStage.css';

export interface PhotoStageHandle {
  /** 到头了：眼前这张往那边顶一下 */
  bump(dir: 1 | -1): void;
  /** 长截图往下、往上滚一截 */
  scroll(dir: 1 | -1): void;
}

export interface PhotoStageProps {
  shell: Shell;
  /** 哪一页（pageKey） */
  page: string;
  /** 开着的那张；没开是 null */
  item: Item | null;
  /** 它是整张列表里的第几张（从 0 数）、一共几张 */
  at: number;
  total: number;
  /** 前后几张，先备好 */
  near: readonly (Item | undefined)[];
  /** 侧栏开着、这一栏多宽：都照变完以后的 */
  sidebar: boolean;
  width: number;
  onTurn(dir: 1 | -1): void;
  onClose(): void;
  onMenu(item: Item, at: { x: number; y: number }, extra: readonly MenuEntry[]): void;
  ref?: Ref<PhotoStageHandle>;
}

/** 鼠标在左边、右边这么宽的一截里，那边的圆钮浮出来 */
const NEAR = 0.22;
/** ↓ ↑ 一下滚多少 */
const SCROLL = 160;

export function PhotoStage(props: PhotoStageProps) {
  const { shell, page, item, at, total, near } = props;
  const root = useRef<HTMLDivElement>(null);
  const high = useHeight(root);
  const area = item && high > 0 ? areaOf(props, high) : null;

  const [held, setHeld] = useState<Held<Item>>(NONE);
  const now = high > 0 ? follow(held, { page, item, at, now: performance.now(), swap: tokenMs('--t-swap') }) : held;
  if (now !== held) setHeld(now);
  const outside = held.layers.filter((one) => one.role !== 'out').map((one) => one.item.id);
  useLayoutEffect(() => setPhotosAway(outside), [outside.join()]);
  useLayoutEffect(() => () => setPhotosAway([]), []);

  const [side, setSide] = useState<1 | -1 | 0>(0);
  const latest = useRef(props);
  latest.current = props;
  useEffect(() => {
    const el = root.current;
    if (!el) return;
    const swipe = flipSwipe((dir) => latest.current.onTurn(dir));
    const wheel = (event: WheelEvent) => {
      if (!latest.current.item || event.ctrlKey || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;
      if (event.target instanceof Element && event.target.closest('[data-along="x"]')) return;
      event.preventDefault();
      swipe(event);
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  }, []);

  const on = () => root.current?.querySelector<HTMLElement>('.photo-big[data-role="on"]') ?? null;
  useImperativeHandle(
    props.ref,
    () => ({
      bump: (dir) => {
        const box = on();
        if (box) bump(box, dir);
      },
      scroll: (dir) => on()?.querySelector('.photo-view')?.scrollBy({ top: dir * SCROLL, behavior: reducedMotion() ? 'instant' : 'smooth' }),
    }),
    [],
  );

  // 翻得快时不一路都去要：停下来才备前后几张
  const ready = useRef<HTMLImageElement[]>([]);
  useEffect(() => {
    if (!item) return void (ready.current = []);
    const timer = setTimeout(() => {
      ready.current = near.flatMap((one) => {
        const src = localOriginal(one?.media?.[0]?.thumb ?? null);
        return src ? [Object.assign(new Image(), { src })] : [];
      });
    }, tokenMs('--t-control'));
    return () => clearTimeout(timer);
  }, [item?.id]);

  const onMove = (event: PointerEvent<HTMLElement>) => {
    if (!area) return;
    const x = (event.clientX - event.currentTarget.getBoundingClientRect().left - area.x) / area.w;
    setSide(x < NEAR ? -1 : x > 1 - NEAR ? 1 : 0);
  };
  const onContextMenu = (event: MouseEvent) => {
    if (!item) return;
    event.preventDefault();
    const image = item.media?.[0];
    const src = localOriginal(image?.thumb ?? null);
    const extra = image && src ? imageFileRows(shell, { src, width: image.width, height: image.height, name: photoName(item.lead), original: item.id }) : [];
    props.onMenu(item, { x: event.clientX, y: event.clientY }, extra);
  };
  const nav = (dir: 1 | -1, name: 'back' | 'forward', label: string, tip: string) => (
    <button
      type="button"
      className="photo-nav"
      data-side={dir}
      data-near={(side === dir && (dir < 0 ? at > 0 : at < total - 1)) || undefined}
      aria-label={label}
      data-tip={label}
      data-tip-key={tip}
      tabIndex={-1}
      onClick={(event) => {
        event.stopPropagation();
        props.onTurn(dir);
      }}
    >
      <Icon name={name} size="lg" />
    </button>
  );
  const spots = area && ({ '--area-x': `${area.x}px`, '--area-y': `${area.y}px`, '--area-w': `${area.w}px`, '--area-h': `${area.h}px` } as CSSProperties);
  return (
    <div
      ref={root}
      className="photo-stage"
      data-open={item ? '' : undefined}
      data-swipe="own"
      style={spots ?? undefined}
      onClick={item ? props.onClose : undefined}
      onPointerMove={onMove}
      onPointerLeave={() => setSide(0)}
      onContextMenu={onContextMenu}
    >
      {held.layers.map((layer) => (
        <PhotoBig key={layer.key} shell={shell} layer={layer} area={area} root={() => root.current!} onGone={() => setHeld((was) => without(was, layer.key))} />
      ))}
      {item && nav(-1, 'back', '上一张', '←')}
      {item && nav(1, 'forward', '下一张', '→')}
    </div>
  );
}

/** 图能占多大：左右和墙一条线，上面让开工具栏，底下让开那一条。这一层从侧栏右边（收着时是窗口边进来 win-inset）量起 */
function areaOf({ sidebar, width }: Pick<PhotoStageProps, 'sidebar' | 'width'>, high: number): Rect {
  const [side, gap, inset] = [tokenPx('--row-x'), tokenPx('--sp-20'), tokenPx('--win-inset')];
  const y = inset + tokenPx('--block-inset') + tokenPx('--tb-band') + gap;
  return { x: side + (sidebar ? tokenPx('--block-inset') : -inset), y, w: width - side * 2, h: Math.max(1, high - y - gap - tokenPx('--h-foot')) };
}

function useHeight(root: { current: HTMLElement | null }): number {
  const [high, setHigh] = useState(0);
  useLayoutEffect(() => {
    const el = root.current;
    if (!el) return;
    const measure = () => setHigh(el.clientHeight);
    measure();
    const watch = new ResizeObserver(measure);
    watch.observe(el);
    return () => watch.disconnect();
  }, []);
  return high;
}

// 看大图（第 1 段第 20 张工单，照新原型 推特.js 的 viewer、样式-推特.css「看大图」）：像「快速查看」，
// 点详情里的图，图从原来的位置放大到窗口正中，背后铺一层深色、把后面糊掉；系统的红绿灯照样在上面。
// 几张图时右上写「2 / 5」，左右两颗圆按钮、← →、两指轻扫翻，一次一张，到头停住（顶一下，不绕回）。
// 右上「下载」「导出」两颗（FileButtons，下载与导出第 03 张）：下载存进资料库，导出选 WebP 或 PNG（saveImage）；Esc、空格、点图外面的深色关掉，图缩回原来那张。
// 不下载、从原网站看的图（媒体下载第 01 张）：打不开时画和详情里一样的「原图已不可访问」，不说「在资料库里」。
// 打得开的照样能导出原尺寸图：外框叫后台从原网站取那张再存（待定第 42 张）；导的时候才发现原网站拿不到了，也换成替换图。
// 动图（待定第 42 张）：放大以后照样循环播、没声音（系统设了减少动态效果就停在第一帧）；导出那颗点了直接导成 MP4，不出格式菜单。
// 只在备份里的（备份整理第 10 张）：替换图上一颗「从备份恢复」，和详情里一样；本机的打不开、备份里还有的也画替换图，写「本机文件已丢失」。
// 开着时后面的整个界面（#root）是 inert：点不到、Tab 走不过去；菜单、提示条画在另外几层，照常能点。
import { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type CSSProperties } from 'react';
import { createPortal } from 'react-dom';
import type { Shell } from '../../bridge';
import { Icon } from '../../icons';
import { restorable, RestoreAction, useHeldBackup } from '../../media-files';
import { Button, LOCAL_LOST_LABEL, Picture, reducedMotion, unavailableLabel } from '../../parts';
import { FileButtons } from './FileButtons';
import { useViewerInput } from './useViewerInput';
import { bump, slideIn, zoomIn, zoomOut } from './viewerMotion';
import { stepTo, type ViewImage } from './viewerModel';
import { closeViewer, goneViewer, viewerStore, type Viewing } from './viewerStore';
import './viewer.css';

export function ImageViewer({ shell }: { shell: Shell }) {
  const viewing = useSyncExternalStore(viewerStore.subscribe, viewerStore.snapshot);
  // 菜单栏里点了什么（返回、撤销、设置……）：先关掉看大图，那件事照常做
  useEffect(
    () =>
      shell.subscribe((event) => {
        if (event.type === 'command') closeViewer();
      }),
    [shell],
  );
  if (!viewing) return null;
  return createPortal(<Viewer key={viewing.id} viewing={viewing} shell={shell} />, document.body);
}

function Viewer({ viewing, shell }: { viewing: Viewing; shell: Shell }) {
  const { images, from, leaving } = viewing;
  const [index, setIndex] = useState(viewing.index);
  // 没打开的那一张（第几张、点了几次重试）
  const [failed, setFailed] = useState<number | null>(null);
  const [tries, setTries] = useState(0);
  const root = useRef<HTMLDivElement>(null);
  const dim = useRef<HTMLDivElement>(null);
  // 放大、翻页动画动的那一块：图片是 <img>，动图是 <video>
  const img = useRef<HTMLElement | null>(null);
  const hold = (el: HTMLElement | null) => {
    img.current = el;
  };
  const [still] = useState(reducedMotion);
  const moved = useRef<-1 | 1 | null>(null);
  const image = images[index]!;
  const many = images.length > 1;
  const held = image.file?.item ?? image.original;
  const backup = useHeldBackup(held);
  const restore = held !== undefined && backup && restorable(backup, { image: image.file?.name }) ? <RestoreAction item={held} backup={backup} /> : undefined;

  const chrome = () => [...(root.current?.querySelectorAll<HTMLElement>('.qv-bar, .qv-nav') ?? [])];
  const flip = (delta: -1 | 1) => {
    const next = stepTo(index, delta, images.length);
    if (next === null) {
      if (img.current) bump(img.current, delta);
      return;
    }
    moved.current = delta;
    setFailed(null);
    setIndex(next);
  };
  useViewerInput(root, { close: closeViewer, flip });

  // 打开：后面的界面点不到，焦点挪进来，放大出来
  useLayoutEffect(() => {
    const behind = document.getElementById('root');
    if (behind) behind.inert = true;
    root.current?.focus({ preventScroll: true });
    if (dim.current) zoomIn({ dim: dim.current, img: img.current, chrome: chrome(), from });
    return () => {
      if (behind) behind.inert = false;
    };
    // 只在打开时放一次
  }, []);

  // 翻到的那一张滑进来
  useLayoutEffect(() => {
    if (moved.current === null || !img.current) return;
    slideIn(img.current, moved.current);
    moved.current = null;
  }, [index]);

  // 关：后面的界面马上能点，缩回去放完才拿掉，焦点还给点开它的那个
  useEffect(() => {
    if (!leaving || !dim.current) return;
    const behind = document.getElementById('root');
    if (behind) behind.inert = false;
    void zoomOut({ dim: dim.current, img: img.current, chrome: chrome(), from }).then(() => {
      goneViewer(viewing.id);
      viewing.returnFocus?.focus({ preventScroll: true });
    });
  }, [leaving]);

  return (
    <div
      ref={root}
      className="qv"
      role="dialog"
      aria-modal="true"
      aria-label="查看大图"
      tabIndex={-1}
      data-swipe="own"
      data-leaving={leaving ? '' : undefined}
      onClick={(event) => {
        if (event.target === event.currentTarget || event.target === dim.current) closeViewer();
      }}
    >
      <div ref={dim} className="qv-dim" />
      {image.src === null || (failed === index && (image.remote || restore)) ? (
        <Picture
          src={null}
          lostLabel={image.lost ?? (image.src !== null && !image.remote ? LOCAL_LOST_LABEL : unavailableLabel('image'))}
          action={restore}
          className="qv-lost"
          style={sized(image)}
        />
      ) : failed === index ? (
        <Failed
          onRetry={() => {
            setFailed(null);
            setTries((n) => n + 1);
          }}
        />
      ) : image.clip ? (
        <video
          key={`${index}-${tries}`}
          ref={hold}
          className="qv-img"
          src={image.src}
          muted
          loop
          playsInline
          autoPlay={!still}
          aria-label={many ? `动图，第 ${index + 1} 张，共 ${images.length} 张` : '动图'}
          style={sized(image)}
          onError={() => setFailed(index)}
        />
      ) : (
        <img
          key={`${index}-${tries}`}
          ref={hold}
          className="qv-img"
          src={image.src}
          alt={many ? `第 ${index + 1} 张，共 ${images.length} 张` : '图片'}
          style={sized(image)}
          draggable={false}
          onError={() => setFailed(index)}
        />
      )}
      {many && (
        <>
          <button type="button" className="qv-nav part-focus" data-side="l" disabled={index === 0} aria-label="上一张" data-tip="上一张" data-tip-key="←" onClick={() => flip(-1)}>
            <Icon name="back" size="lg" />
          </button>
          <button
            type="button"
            className="qv-nav part-focus"
            data-side="r"
            disabled={index === images.length - 1}
            aria-label="下一张"
            data-tip="下一张"
            data-tip-key="→"
            onClick={() => flip(1)}
          >
            <Icon name="forward" size="lg" />
          </button>
        </>
      )}
      <div className="qv-bar">
        {many && (
          <span className="qv-count" aria-live="polite">
            {index + 1} / {images.length}
          </span>
        )}
        <FileButtons shell={shell} image={image} off={failed === index || image.src === null} onGone={() => setFailed(index)} />
        <button type="button" className="qv-btn part-focus" data-act="close" aria-label="关闭" data-tip="关闭" data-tip-key="Esc" onClick={closeViewer}>
          <Icon name="close" size="lg" />
        </button>
      </div>
    </div>
  );
}

/** 知道原图多大时先按它占好位置（不超过窗口的 86% 宽、82% 高，比这小的不放大），图下好之前放大动画的终点就是对的 */
function sized(image: ViewImage): CSSProperties | undefined {
  if (image.width <= 0 || image.height <= 0) return undefined;
  return { '--iw': `${image.width}px`, '--ratio': String(image.width / image.height) } as CSSProperties;
}

function Failed({ onRetry }: { onRetry(): void }) {
  return (
    <div className="qv-fail" role="alert">
      <Icon name="image" size="xl" />
      <b>无法打开此图片</b>
      <span>原图可能已被移走，或尚未保存完成</span>
      <Button variant="primary" size="sm" icon="retry" onClick={onRetry}>
        重试
      </Button>
    </div>
  );
}

// 真 PDF 的那个框（电脑上的文件第 03 张）：里面是系统自带的 PDF 预览。它只在载入时按框的宽度缩放一次，框后来变窄
// （拖分隔线、缩小窗口、从铺满回到分栏）纸张右边会被切掉。所以框变得比载入时窄，就让里面照旧按载入时的宽度排、整个按比例缩小：
// 不重新载入，翻到第几页不丢。比载入时宽了照实际宽度给，纸张居中。
import { useLayoutEffect, useRef, useState } from 'react';

export function PdfFrame({ src, title }: { src: string; title: string }) {
  const box = useRef<HTMLDivElement>(null);
  const [fit, setFit] = useState<{ width: number; scale: number } | null>(null);
  useLayoutEffect(() => {
    const element = box.current!;
    const loaded = element.clientWidth;
    const watch = new ResizeObserver(() => {
      const now = element.clientWidth;
      setFit(now > 0 && now < loaded ? { width: loaded, scale: now / loaded } : null);
    });
    watch.observe(element);
    return () => watch.disconnect();
  }, [src]);
  const shrunk = fit ? { width: fit.width, height: `${100 / fit.scale}%`, transform: `scale(${fit.scale})` } : undefined;
  return (
    <div className="pdf-box" ref={box}>
      <iframe key={src} className="pdf-frame" src={src} title={title} style={shrunk} />
    </div>
  );
}

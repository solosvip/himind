// 「图片文字」那一行：一颗胶囊，认好了点它，这一行下面展开一张卡片——左边小图（点了回到正文里那张图），右边它上面的字，指着能单独复制。
// 只管画：去不去认、复制、滚到哪由用它的地方交进来。
import { useEffect, useRef, useState } from 'react';
import type { ItemPicture } from '../../bridge';
import { Icon } from '../../icons';
import { Button, Picture, RowButton } from '../../parts';
import { copiedWords, hasWords, picturesLook } from './look';
import './pictureText.css';

/** 一张图的字先露几行（pictureText.css 里是同一个数） */
const FIRST = 6;
/** 一张图这么多字以上先收着；卡片里一共这么多字以上，底下也放一颗「收起」 */
const LONG = 300;

/** 一张截图能认出几百行：先露几行，点了再展开 */
function Words({ text }: { text: string }) {
  const [open, setOpen] = useState(false), lines = text.split('\n').length, long = lines > FIRST + 2 || text.length > LONG;
  return (
    <>
      <p data-content="" data-clip={(long && !open) || undefined}>{text}</p>
      {long && <Button size="sm" variant="plain" aria-expanded={open} onClick={() => setOpen(!open)}>{open ? '收起' : '展开全文'}</Button>}
    </>
  );
}

interface PictureTextsProps {
  pictures: readonly ItemPicture[];
  /** 点了、后台还没回话 */
  busy: boolean;
  /** 提示条上点了「查看」：展开，滚到这一张 */
  openAt: { file: string } | null;
  onRead(files: string[]): void;
  onCopy(text: string): void;
  onShow(picture: ItemPicture): void;
}

export function PictureTexts({ pictures, busy, openAt, onRead, onCopy, onShow }: PictureTextsProps) {
  const { cap, note, rest, files } = picturesLook(pictures), shown = pictures.filter(hasWords);
  const [open, setOpen] = useState(false), capsule = useRef<HTMLButtonElement>(null), card = useRef<HTMLElement>(null);
  const many = pictures.length > 1, expanded = open && shown.length > 0;
  useEffect(() => {
    if (!openAt) return;
    setOpen(true);
    requestAnimationFrame(() => card.current?.querySelector(`[data-file="${CSS.escape(openAt.file)}"]`)
        ?.scrollIntoView({ block: 'center', behavior: 'smooth' }));
  }, [openAt]);
  const close = () => {
    setOpen(false);
    capsule.current?.focus();
  };
  return (
    <div className="pt" data-open={expanded || undefined}>
      {cap && (
        <Button
          ref={capsule}
          size="sm"
          className="pt-cap"
          busy={busy || cap.act === 'busy'}
          aria-expanded={cap.act === 'open' ? expanded : undefined}
          onClick={() => (cap.act === 'open' ? setOpen(!open) : onRead(files))}
        >
          {cap.label}
          {cap.act === 'open' && <Icon name={expanded ? 'up' : 'chevronD'} size="sm" />}
        </Button>
      )}
      {note && <span className="pt-note">{note}</span>}
      {rest && <Button size="sm" variant="plain" busy={busy} onClick={() => onRead(files)}>{rest}</Button>}
      {expanded && (
        <section className="pt-card" aria-label="图片文字" ref={card}>
          <header>
            <Button size="sm" variant="plain" onClick={() => onCopy(copiedWords(pictures))}>{many ? '全部复制' : '复制'}</Button>
            <Button size="sm" variant="plain" onClick={() => onRead(pictures.map((one) => one.file))}>重新识别</Button>
            <Button size="sm" variant="plain" onClick={close}>收起</Button>
          </header>
          <ol>
            {shown.map((one) => (
              <li key={one.file} data-file={one.file}>
                <button type="button" className="pt-thumb part-focus" aria-label={`查看图 ${one.n}`} onClick={() => onShow(one)}>
                  <Picture src={one.src} />
                </button>
                <div>
                  {many && <small>图 {one.n}</small>}
                  <Words text={one.text.trim()} />
                </div>
                {many && <RowButton icon="copy" label="复制" onClick={() => onCopy(one.text.trim())} />}
              </li>
            ))}
          </ol>
          {copiedWords(pictures).length > LONG && <footer><Button size="sm" variant="plain" onClick={close}>收起</Button></footer>}
        </section>
      )}
    </div>
  );
}

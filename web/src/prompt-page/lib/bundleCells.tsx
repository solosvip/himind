// 墙上的合集（提示词第 07 张）：一条收藏里给了很多条提示词的，收成一格，点它在那一排下面摊开，再点收起。
// 图片的是一小张印样：每一小格是一条的画面，右下两格写名字、几条（格子小的时候最下面一整行都写字）。
// 视频的占十五秒宽，两行小画面，底下照旧一行名字。
// 小格子里有画面的在前，同一张画面只放一回；没有画面的写题目。摊开的时候画面飞到自己的位置上去（data-mini 写着去哪一格），这里只剩空格子。
import { Fragment, memo, useMemo, type MouseEvent, type ReactNode } from 'react';
import type { Prompt } from '../../bridge';
import { Icon } from '../../icons';
import { Picture, Words } from '../../parts';
import type { Bundle } from '../../prompts';
import { countText } from '../../shared';
import { keyOf } from './entries';
import { filmOf } from './filmClip';
import { leadLines } from './leadLines';
import { shotsOf } from './pictureRows';
import { filmSpace, px } from './sizes';
import './filmCell.css';
import './bundleCells.css';

export interface BundleCellProps {
  bundle: Bundle;
  /** 正摊开着 */
  spread: boolean;
  width: number;
  height: number;
  onTurn(bundle: string, on: boolean): void;
}

interface Mini {
  key: string;
  title: string;
  src: string | null;
}

/** 小格子里放哪几条 */
export function minisOf(prompts: readonly Prompt[], pictureOf: (prompt: Prompt) => string | null, most: number): Mini[] {
  const seen = new Set<string>();
  const some = prompts.map((one): Mini => {
    const src = pictureOf(one), fresh = src !== null && !seen.has(src);
    if (fresh) seen.add(src);
    return { key: keyOf(one.id), title: one.title, src: fresh ? src : null };
  });
  return [...some.filter((one) => one.src !== null), ...some.filter((one) => one.src === null)].slice(0, most);
}

/** 分成 columns × lines 格，边都落在整数上；从第 n 格起，横着占 span 格 */
function gridOf({ width, height, columns, lines, gap }: { width: number; height: number; columns: number; lines: number; gap: number }) {
  const x = (n: number) => Math.round(((width + gap) * n) / columns), y = (n: number) => Math.round(((height + gap) * n) / lines);
  return (n: number, span = 1) => {
    const column = n % columns, line = Math.floor(n / columns);
    return { left: x(column), top: y(line), width: x(column + span) - x(column) - gap, height: y(line + 1) - y(line) - gap };
  };
}

function MiniCell({ mini, style }: { mini: Mini | undefined; style: React.CSSProperties }) {
  return (
    <span className="prompt-mini" style={style}>
      {mini && (mini.src === null ? <span className="prompt-mini-words">{mini.title}</span> : <Picture src={mini.src} edge={false} data-mini={mini.key} />)}
    </span>
  );
}

type BundleButtonProps = Omit<BundleCellProps, 'width' | 'height'> & { className: string; children: ReactNode };

function BundleButton({ bundle: { key, name, prompts }, spread, onTurn, className, children }: BundleButtonProps) {
  return (
    <button type="button" className={className} data-face="" data-bundle={key} data-spread={spread || undefined} aria-expanded={spread}
      aria-label={`合集「${name}」，${countText(prompts.length, ' ')} 条`} onMouseDown={(event) => event.preventDefault()}
      // 连着点两下的第二下不算：摊开了又马上收起来
      onClick={(event: MouseEvent) => event.detail < 2 && onTurn(key, !spread)}>
      {children}
    </button>
  );
}

const PICTURES = { columns: 4, lines: 3 };
/** 图片的比这窄，名字要占最下面一整行才写得下，比这宽的名字大一档；视频的比这窄，一行少放两格 */
const SMALL_SET = 340, BIG_SET = 480, SMALL_FILM = 480;
/** 写字的那一排比这矮（窗口很窄），名字一行、条数一行写不下，挤成一行 */
const TWO_LINES = 36;
/** 名字一个字多大（type-ui-medium、大一档的 type-body-strong）：两行怎么分照它算 */
const NAME_SIZE = 13, BIG_NAME = 15;

export const PictureBundle = memo(function PictureBundle({ width, height, ...rest }: BundleCellProps) {
  const { bundle: { name, prompts }, spread } = rest, span = width < SMALL_SET ? 4 : 2, shown = 12 - span;
  const minis = useMemo(() => minisOf(prompts, (one) => shotsOf(one)[0]?.small ?? null, shown), [prompts, shown]);
  const at = gridOf({ width, height, gap: px('--sp-2'), ...PICTURES }), words = at(shown, span), big = width >= BIG_SET;
  const most = (words.width - 2 * px('--sp-12')) / (big ? BIG_NAME : NAME_SIZE);
  return (
    <BundleButton className="prompt-set" {...rest}>
      {Array.from({ length: shown }, (_, n) => <MiniCell key={n} mini={minis[n]} style={at(n)} />)}
      <span className="prompt-set-words" data-small={span < 4 ? undefined : words.height < TWO_LINES ? 'line' : ''} data-big={big || undefined} style={words}>
        <b>
          {(span === 4 ? [name] : leadLines(name, most)).map((line, k) => (
            <Fragment key={k}>
              {k > 0 && <br />}
              {span === 4 ? line : <Words text={line} />}
            </Fragment>
          ))}
        </b>
        <span>
          <em>{countText(prompts.length, ' ')}</em>
          <span>条</span>
          <Icon name={spread ? 'up' : 'down'} size="md" />
        </span>
      </span>
    </BundleButton>
  );
});

export const FilmBundle = memo(function FilmBundle({ width, height, ...rest }: BundleCellProps) {
  const { bundle: { name, prompts }, spread } = rest, { cut, foot } = filmSpace(), columns = width < SMALL_FILM ? 4 : 6, cells = columns * 2;
  const high = height - foot, more = prompts.length > cells ? prompts.length - cells + 1 : 0, shown = more ? cells - 1 : cells;
  const minis = useMemo(() => minisOf(prompts, pictureIn, shown), [prompts, shown]);
  const at = gridOf({ width, height: high, gap: cut, columns, lines: 2 });
  return (
    <BundleButton className="prompt-film-set" {...rest}>
      {Array.from({ length: shown }, (_, n) => <MiniCell key={n} mini={minis[n]} style={at(n)} />)}
      {more > 0 && <span className="prompt-mini" style={at(shown)}><span className="prompt-mini-more">{`+${countText(more, ' ')}`}</span></span>}
      <span className="prompt-film-foot">
        <b>{name}</b>
        <span className="prompt-film-count">{`合集 · ${countText(prompts.length, ' ')} 条`}</span>
        <Icon name={spread ? 'up' : 'down'} size="md" />
      </span>
    </BundleButton>
  );
});

/** 视频的取头一格：摊开时它正好是胶片的开头 */
function pictureIn(prompt: Prompt): string | null {
  const { clips, main } = filmOf(prompt), clip = clips[main];
  return clip?.frames[0]?.src ?? clip?.cover?.src ?? null;
}

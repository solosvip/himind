// 列表里一条没画出来以前估它多高（长列表先按估的排，画出来以后量真实的）。推文、文章、文件同一副骨架，同一套算法。照 itemList.css、TweetRow.tsx、ArticleRow.tsx 的样子一段段加：
// 上留白、名字时间那一行、最要紧的那句（最多两行）、接着的话（有图两行、没图三行）、网址那一行、配图（排法照 tweet 的 wallOf，图没下好也一样高）、下留白。
// 按意思搜命中的图不在行里（搜索第 07 张，tweet 的 HitNote）：配图下面多一行，有小图的是小图那么高，没有的是一行小字。
// 关键词搜索时露出来的字里没有搜到的词（待定第 44 张，SearchSnippet）：多一两行小字。
// 待补全的那一条：一句说明，下面「打开原帖」，没有配图。
// 正文按字估几行：中文一个字一个字号宽，英文数字约半个。只是估，差一点没关系，差多了滚动条和跳转会不准。
import type { Item } from '../../bridge';
import { tokenPx, tokenText } from '../../parts';
import { PENDING_NOTE } from '../../shared';
import { textWidth, wallOf } from '../../tweet';
import { listFacts } from './listFacts';
import { gistOf } from './rowGist';

export interface RowMetrics {
  /** 列表那一栏最宽多少（reading-w） */
  reading: number;
  /** 行左右留白（row-x） */
  rowX: number;
  /** 头像宽加它和正文之间的空 */
  side: number;
  /** 上下留白加名字时间那一行 */
  fixed: number;
  /** 最要紧的那句、接着的话：上面空多少、一行多高、字号 */
  textGap: number;
  line: number;
  char: number;
  /** 网址那一行、「打开原帖」：上面空多少、多高 */
  linkGap: number;
  link: number;
  mediaGap: number;
  /** 命中的图不在行里时下面那一行：上面空多少、有小图时多高、只有字时多高 */
  noteGap: number;
  noteThumb: number;
  noteText: number;
  /** 搜到的那句：上面空多少、左边留多少、一行多高、字号 */
  snippetGap: number;
  snippetPad: number;
  snippetLine: number;
  snippetChar: number;
  /** GitHub 项目那张小封面：上面空多少、多高（2:1） */
  projectGap: number;
  projectCover: number;
  /** 每条最底下另加的那一行，连它上面空的 */
  foot: number;
}

/** 一条里除了行头还有什么：最要紧的那句（文章的标题）、接着的话（文章的摘要）、网址、图 */
interface RowParts {
  lead: string;
  rest: string;
  links: boolean;
  media: ReturnType<typeof listFacts>['media'];
}

export function estimateTweet(item: Item, width: number, m: RowMetrics, note: 'thumb' | 'text' | null = null, snippet = false): number {
  if (item.needsCompletion) return m.fixed + textOf(PENDING_NOTE, 3, roomOf(width, m), m) + m.linkGap + m.link;
  const { lead, rest, links } = gistOf(item);
  return estimateRow({ lead, rest, links: links.length > 0, media: item.media }, item, width, m, note, snippet);
}

/** 文章、文件（和一起搜的结果里的图文、视频）；covers：放不放图 */
export function estimateArticle(
  item: Item, width: number, m: RowMetrics, covers = true, note: 'thumb' | 'text' | null = null, snippet = false,
): number {
  const { title, summary, media } = listFacts(item, covers);
  return estimateRow({ lead: title, rest: summary, links: false, media }, item, width, m, note, snippet);
}

/** 一起搜的结果里的一个 GitHub 项目（ProjectRow.tsx）：小封面那么高，右边名字和那句话不会更高 */
export function estimateProject(item: Item, width: number, m: RowMetrics, note: 'thumb' | 'text' | null = null, snippet = false): number {
  return estimateRow({ lead: '', rest: '', links: false, media: [] }, item, width, m, note, snippet) + m.projectGap + m.projectCover;
}

const roomOf = (width: number, m: RowMetrics) => Math.max(m.char * 8, Math.min(m.reading, width) - 2 * m.rowX - m.side);

/** 一段字连它上面的空多高，最多 most 行 */
const textOf = (text: string, most: number, room: number, m: RowMetrics) =>
  text ? m.textGap + Math.min(most, Math.ceil((textWidth(text) * m.char) / room)) * m.line : 0;

function estimateRow(parts: RowParts, item: Item, width: number, m: RowMetrics, note: 'thumb' | 'text' | null, snippet: boolean): number {
  const room = roomOf(width, m);
  const wall = wallOf(parts.media);
  const saidLines = Math.min(2, Math.ceil((textWidth(item.snippet ?? '') * m.snippetChar) / (room - m.snippetPad)));
  const said = snippet && item.snippet ? m.snippetGap + saidLines * m.snippetLine : 0;
  return (
    m.fixed +
    textOf(parts.lead, 2, room, m) +
    textOf(parts.rest, wall ? 2 : 3, room, m) +
    (parts.links ? m.linkGap + m.link : 0) +
    said +
    (wall ? m.mediaGap + room / wall.ratio : 0) +
    (note === null ? 0 : m.noteGap + (note === 'thumb' ? m.noteThumb : m.noteText))
  );
}

let metrics: RowMetrics | null = null;

/** 从令牌里读一次估高要用的数（字体令牌写成「600 15px/22px …」：字号在斜杠前，行高在斜杠后） */
export function rowMetrics(): RowMetrics {
  if (metrics) return metrics;
  const font = (name: string) => {
    const found = tokenText(name).match(/(\d+(?:\.\d+)?)px\/(\d+(?:\.\d+)?)px/);
    return { size: Number(found?.[1] ?? 0), line: Number(found?.[2] ?? 0) };
  };
  const body = font('--type-body-tight');
  const ui = font('--type-ui').line;
  const caption = font('--type-caption');
  metrics = {
    reading: tokenPx('--reading-w'),
    rowX: tokenPx('--row-x'),
    side: tokenPx('--avatar-md') + tokenPx('--sp-12'),
    fixed: 2 * tokenPx('--sp-20') + ui,
    textGap: tokenPx('--sp-4'),
    line: body.line,
    char: body.size,
    linkGap: tokenPx('--sp-8'),
    link: ui,
    mediaGap: tokenPx('--sp-12'),
    noteGap: tokenPx('--sp-8'),
    noteThumb: tokenPx('--hit-thumb'),
    noteText: caption.line,
    snippetGap: tokenPx('--sp-6'),
    snippetPad: tokenPx('--sp-8'),
    snippetLine: caption.line,
    snippetChar: caption.size,
    projectGap: tokenPx('--sp-8'),
    projectCover: tokenPx('--project-thumb-w') / 2,
    foot: tokenPx('--sp-12') + tokenPx('--h-tag'),
  };
  return metrics;
}

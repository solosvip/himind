// 框上面的一行：收藏是作者的头像，主题、提示词是图标；中间题目和下面一行，搜的词标黄；右边写它是哪儿的。
import type { ReactNode } from 'react';
import { directionIcon, Icon, type IconName } from '../../icons';
import { Avatar, FileBadge, Keycap, Marked } from '../../parts';
import { projectFacts } from '../../projects';
import { KIND_ICONS, KIND_NAMES } from '../../prompts';
import { suggestionName, type Suggestion } from '../../search';
import { dateText, pangu } from '../../shared';
import { sourceById } from '../../sources';
import { around, holds, itemWords, type Row } from './rows';
import { suggestionFace, suggestionIcon } from './suggestionLead';

interface LineProps {
  lead: ReactNode;
  /** 图标垫一块浅灰，头像不垫 */
  tile?: boolean;
  title: ReactNode;
  under?: ReactNode;
  where: ReactNode;
  /** 只有一行字：矮一点 */
  slim?: boolean;
  hi: boolean;
  onPick(): void;
  onHover(): void;
}

function Line({ lead, tile = false, title, under, where, slim, hi, onPick, onHover }: LineProps) {
  return (
    <button
      type="button"
      className="askbar-row"
      role="option"
      aria-selected={hi}
      data-hi={hi || undefined}
      data-slim={slim || undefined}
      ref={(el) => {
        if (hi) el?.scrollIntoView({ block: 'nearest' });
      }}
      // 光标留在框里，接着打字
      onMouseDown={(event) => event.preventDefault()}
      onClick={onPick}
      // 列表在鼠标底下自己滚过去也会报一下，没真挪的不算
      onMouseMove={({ movementX, movementY }) => hi || (!movementX && !movementY) || onHover()}
    >
      <span className="askbar-lead" data-tile={tile || undefined}>{lead}</span>
      <span className="askbar-words" data-content="">
        {slim ? <span>{title}</span> : <b>{title}</b>}
        {under && <small>{under}</small>}
      </span>
      <span className="askbar-where">{where}</span>
    </button>
  );
}

const icon = (name: IconName) => <Icon name={name} size="md" />;

export interface BarRowProps extends Pick<LineProps, 'hi' | 'onPick' | 'onHover'> {
  row: Row;
  words: readonly string[];
  now: Date;
}

export function BarRow({ row, words, now, ...rest }: BarRowProps) {
  const marked = (text: string) => <Marked text={text} words={words} />;
  if (row.kind === 'topic') {
    const { name, line, path } = row.topic, chain = path.map((one) => one.name).join(' › ');
    return <Line {...rest} lead={icon('ginkgo')} tile title={marked(name)} under={marked(line ? around(line, words) : chain)} where="知识库" />;
  }
  if (row.kind === 'claim') {
    const { text, topic } = row.claim;
    return <Line {...rest} lead={icon('library')} tile title={marked(around(text, words))} under={topic.name} where="知识库" />;
  }
  if (row.kind === 'entry') {
    const { title, summary, direction } = row.entry;
    return <Line {...rest} lead={icon(directionIcon(direction.icon))} tile title={marked(title)} under={marked(around(summary, words))} where="知识库" />;
  }
  if (row.kind === 'prompt') {
    const { title, line, text, chinese, kind } = row.prompt, said = [line, chinese?.text, text].filter((one) => one !== null && one !== undefined);
    const under = (holds(title, words) ? undefined : said.find((one) => holds(one, words))) ?? said[0] ?? '';
    return (
      <Line {...rest} lead={icon(KIND_ICONS[kind])} tile title={marked(title)} under={marked(around(under.slice(0, LONG), words))}
        where={`${KIND_NAMES[kind]}提示词`} />
    );
  }
  const { item } = row, source = sourceById(item.source), { title, under } = source?.look === 'project' ? projectWords(item) : itemWords(item, words);
  const who = item.authorName ? <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="sm" /> : null;
  const face = item.file ? <FileBadge ext={item.file.ext} /> : who;
  return (
    <Line {...rest} lead={face ?? icon(source?.icon ?? 'page')} tile={!face} title={marked(title)} under={marked(around(under, words))}
      where={pangu(`${source?.name ?? ''} · ${dateText(item.savedAt, now)}`)} />
  );
}

/** 一条提示词可能上万字，只看开头这么多 */
const LONG = 4000;
const projectWords = (item: Parameters<typeof projectFacts>[0]) => {
  const { name, line } = projectFacts(item);
  return { title: name, under: line };
};

export interface OptionRowProps extends Pick<LineProps, 'hi' | 'onPick' | 'onHover'> {
  one: Suggestion;
  words: readonly string[];
  /** 右边写什么：直接打字、@、# 找到的写是哪一种 */
  where: string;
}

/** 能挑的一个条件 */
export const OptionRow = ({ one, words, ...rest }: OptionRowProps) => (
  <Line {...rest} lead={suggestionFace(one) ?? icon(suggestionIcon(one))} title={<Marked text={suggestionName(one)} words={words} />} />
);

export interface SayRowProps extends Pick<LineProps, 'hi' | 'onPick' | 'onHover'> {
  icon: IconName;
  text: string;
  /** 右边写按什么键 */
  shortcut?: string;
}

/** 能说的一句、回车以外的另一种用法 */
export const SayRow = ({ icon: name, text, shortcut, ...rest }: SayRowProps) => (
  <Line {...rest} slim lead={icon(name)} title={text} where={shortcut && <Keycap>{shortcut}</Keycap>} />
);

// 一份报告凭哪几条写的：知识库、收藏、GitHub、提示词、网页分开列，号就是正文里的小数字。点一条在右边打开它。正在写的还没定用哪几条，列着找到的全部、不写号。
import type { Report, ReportSource } from '../../bridge';
import { thumbOf } from '../../item-list';
import { Picture } from '../../parts';
import { sourceById } from '../../sources';
import { titleOf } from './readReport';
import { SourceFace, whoSaid } from './SourceFace';
import { hold } from './spot';
import '../../styles/reportPage.css';
import './sourceList.css';

const GROUPS: readonly (readonly [ReportSource['group'], string])[] = [
  ['knowledge', '知识库'], ['item', '收藏'], ['github', 'GitHub'], ['prompt', '提示词'], ['web', '网页'],
];

export interface SourceListProps {
  report: Report;
  now: Date;
  onOpen(source: ReportSource): void;
}

export function SourceList({ report: { sources, state }, now, onOpen }: SourceListProps) {
  const rows = sources.map((source, at) => ({ source, n: at + 1 }));
  const groups = GROUPS.map(([group, name]) => ({ name, rows: rows.filter((one) => one.source.group === group) })).filter((one) => one.rows.length > 0);
  return (
    <div className="rp-sources" data-content="">
      {groups.map((group) => (
        <section key={group.name}>
          {groups.length > 1 && <h3>{group.name}</h3>}
          <ul>{group.rows.map((one) => <li key={one.source.key}><SourceRow {...one} n={state === 'writing' ? null : one.n} {...{ now, onOpen }} /></li>)}</ul>
        </section>
      ))}
    </div>
  );
}

function SourceRow({ source, n, now, onOpen }: { source: ReportSource; n: number | null; now: Date; onOpen: SourceListProps['onOpen'] }) {
  const { name, where } = whoSaid(source, now), title = titleOf(source), thumb = source.item && thumbOf(source.item);
  const repo = source.item && sourceById(source.item.source)?.look === 'project';
  const open = () => {
    if (source.gone) return;
    // 从这里点开的没有哪一处：上回点的那颗小数字不接着亮
    hold(null);
    onOpen(source);
  };
  return (
    <button type="button" className="rp-source part-focus" aria-disabled={source.gone || undefined} onClick={open}>
      {n !== null && <span className="rp-source-n">{n}</span>}
      <SourceFace source={source} size="xs" />
      <span className="rp-source-text">
        <b data-repo={repo || undefined}>{title}</b>
        <small>{source.gone ? '原内容已删除' : [name === title ? null : name, where].filter(Boolean).join(' · ')}</small>
      </span>
      {thumb && <Picture className="rp-source-pic" src={thumb} alt="" />}
    </button>
  );
}

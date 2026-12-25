// 墙最上面占着位置的那几块：正在收进来的 GitHub 项目（GitHub这条线第 12 张）。大小、左右和墙上「新收藏的」那一堆一样，收好了原处换成真的封面。
// 封面先画星图；下面写走到哪了，没收成的写原因，能重试、移除。点封面在 GitHub 上打开。
import type { CSSProperties } from 'react';
import { FetchNote, type InboxHandle } from '../../inbox';
import { Button, showToast } from '../../parts';
import { ProjectCover } from '../../projects';
import type { Incoming } from './incoming';
import { wallSizes } from './sizes';
import { columnsOf, fitting } from './wallLayout';
import './homeIncoming.css';

export interface HomeIncomingProps {
  list: readonly Incoming[];
  inbox: InboxHandle;
  /** 墙里放得了东西的宽 */
  width: number;
  now: Date;
  onVisit(url: string): void;
}

/** 标题：还在收的有几个；全都没收成时说没收成 */
export function incomingTitle(list: readonly Incoming[]): { title: string; note: string | null } {
  const failed = list.filter((one) => one.fetch.state === 'failed').length, going = list.length - failed;
  if (going === 0) return { title: `${failed} 个项目未能收藏`, note: null };
  return { title: `正在收藏 ${going} 个项目`, note: failed ? `${failed} 个未能收藏` : null };
}

export function HomeIncoming({ list, inbox, width, now, onVisit }: HomeIncomingProps) {
  const sizes = wallSizes();
  const size = sizes.tiers[fitting('m', width, sizes)];
  const { xs, tile } = columnsOf(width, size);
  const { title, note } = incomingTitle(list);
  const rows = Math.ceil(list.length / xs.length), height = tile / 2 + size.text;
  const run = async (what: string, act: () => ReturnType<InboxHandle['retry']>) => {
    const result = await act();
    if (!result.ok) showToast(`${what}：${result.message}`, { icon: 'alert' });
    return result.ok;
  };
  const remove = async (url: string) => {
    if (!(await run('未能移除', () => inbox.remove(url)))) return;
    showToast('已移除', { actions: [{ label: '撤销', onClick: () => void run('未能撤销', () => inbox.restore(url)) }] });
  };
  return (
    <section className="home-incoming" aria-label={title}>
      <h2 className="home-incoming-title">
        <b>{title}</b>
        {note && <span>{note}</span>}
      </h2>
      <div className="home-incoming-wall" style={{ height: rows * height + (rows - 1) * size.gapY }}>
        {list.map(({ link, fetch }, at) => {
          const style: CSSProperties = { left: xs[at % xs.length], top: Math.floor(at / xs.length) * (height + size.gapY), width: tile, height };
          const project = { id: link.url.toLowerCase(), owner: link.owner, name: link.name, line: '', language: null, stars: null, cover: null };
          return (
            <div key={project.id} className="home-incoming-one" data-state={fetch.state} style={style}>
              <button type="button" className="home-incoming-cover part-focus" data-tip="在 GitHub 上打开" aria-label={`在 GitHub 上打开 ${link.name}`}
                onClick={() => onVisit(link.url)}>
                <ProjectCover project={project} category={undefined} />
              </button>
              <div className="project-name">{link.name}</div>
              <div className="home-incoming-note" title={fetch.why ?? undefined}>
                <FetchNote fetch={fetch} now={now} />
              </div>
              {fetch.state === 'failed' && (
                <div className="home-incoming-acts">
                  {fetch.canRetry && (
                    <Button size="sm" onClick={() => void run('未能重试', () => inbox.retry(link.url))}>
                      重试
                    </Button>
                  )}
                  <Button size="sm" variant="plain" onClick={() => void remove(link.url)}>
                    移除
                  </Button>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </section>
  );
}

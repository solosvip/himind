// 相近的项目（GitHub这条线第 10 张）：标签下面、说明书上面，最像的几个，一个是小封面、名字和一句话，点了详情就换成它，工具栏「‹」退回来。
// 后台照语义搜索算好的那份挑，不够像的不列；一个都没有就整块不出现。
import { useEffect, useRef, useState } from 'react';
import type { Item, Shell } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { ProjectCover, projectFacts, ProjectLine } from '../../projects';
import './related.css';

/** 和 item 相近的几个；还没回话是 null，没要到当没有。列着的哪个变了（换了封面、移到废纸篓）、自己从废纸篓放回来了再问一回，问的时候留着原来的 */
export function useRelated(shell: Shell, item: Item): readonly Item[] | null {
  const { id, trashed } = item;
  const [answer, setAnswer] = useState<{ id: number; items: readonly Item[] } | null>(null);
  const [turn, again] = useState(0);
  const shown = useRef<readonly Item[]>([]);
  shown.current = answer?.id === id ? answer.items : [];
  useEffect(() => {
    let live = true;
    void shell.related(id).then((result) => live && setAnswer((now) => ({ id, items: result.ok ? result.value : now?.id === id ? now.items : [] })));
    return () => {
      live = false;
    };
  }, [shell, id, trashed, turn]);
  useEffect(
    () => shell.subscribe((event) => {
      if (event.type === 'changed' && (event.ids === null || shown.current.some((one) => event.ids!.includes(one.id)))) again((n) => n + 1);
    }),
    [shell],
  );
  return answer?.id === id ? answer.items : null;
}

export function Related({ items, categoryOf, onOpen }: {
  items: readonly Item[];
  categoryOf(item: Item): ShownCategory | undefined;
  onOpen(item: Item): void;
}) {
  return (
    <section className="project-near" aria-label="相近的项目">
      <h2>相近的项目</h2>
      <ul>
        {items.map((one) => {
          const project = projectFacts(one);
          return (
            <li key={one.id}>
              <button type="button" className="project-near-one part-focus" onClick={() => onOpen(one)}>
                <ProjectCover className="project-near-cover" project={project} category={categoryOf(one)} />
                <span className="project-near-text" data-content="">
                  <span className="project-name">{project.name}</span>
                  <ProjectLine line={project.line} />
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    </section>
  );
}

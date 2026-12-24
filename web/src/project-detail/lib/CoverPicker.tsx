// 换封面的小面板（GitHub这条线第 09 张）：能换的几张两张一排，现在用的那张一圈强调色；点一张就换，面板留着，能接着比；
// 最后一格是自己选一张图。点了马上圈到那张上，后台没换成的圈回原来那张、说原因。
import { useRef, useState } from 'react';
import type { ProjectCoverChoice, Result } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { openPanel, showToast } from '../../parts';
import { ProjectCover, type ProjectFacts } from '../../projects';
import { dateText } from '../../shared';

export interface CoverPickerProps {
  /** 列表里那一行：cover 是现在画着的那张 */
  project: ProjectFacts;
  category: ShownCategory | undefined;
  covers: readonly ProjectCoverChoice[];
  onUse(name: string): Promise<Result<ProjectCoverChoice[]>>;
  /** 自己选一张：先关上面板（系统的选文件窗口一出来它也会关） */
  onAdd(): void;
}

const LABELS = { original: '默认封面', moved: 'HiGitHub 封面', own: '自选' } as const;

function label({ kind, at }: ProjectCoverChoice, now: Date): string {
  return at ? `${LABELS[kind]} · ${dateText(at, now)}` : LABELS[kind];
}

export const coverTrouble = (result: Extract<Result<unknown>, { ok: false }>) =>
  showToast(result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message, { icon: 'alert' });

export function openCoverPicker(anchor: HTMLElement, props: CoverPickerProps) {
  openPanel(anchor, (close) => <CoverPicker {...props} onAdd={() => (close(), props.onAdd())} />, { align: 'end', label: '更换封面' });
}

function CoverPicker({ project, category, covers: first, onUse, onAdd }: CoverPickerProps) {
  // 默认的那张正用着时后台不写小图：就是列表里画着的这张；换走以后没给新地址的也接着画它
  const [covers, setCovers] = useState(() => first.map((one) => (one.current && !one.src ? { ...one, src: project.cover } : one)));
  /** 点了、后台还没回话的 */
  const [picked, setPicked] = useState<string | null>(null);
  const turn = useRef(0);
  const now = new Date();
  const worn = picked ?? covers.find((one) => one.current)?.name;

  const use = async (name: string) => {
    if (name === worn) return;
    const mine = ++turn.current;
    setPicked(name);
    const result = await onUse(name);
    // 后来又点了别的：照后点的那回
    if (mine !== turn.current) return;
    setPicked(null);
    if (!result.ok) return coverTrouble(result);
    setCovers((was) => result.value.map((one) => ({ ...one, src: one.src ?? was.find((old) => old.name === one.name)?.src ?? null })));
  };

  return (
    <div className="cover-pick">
      {covers.map((one) => (
        <button key={one.name} type="button" className="cover-choice" aria-pressed={one.name === worn} onClick={() => void use(one.name)}>
          <ProjectCover project={{ ...project, cover: one.src }} category={category} hit={one.name === worn} />
          <span>{label(one, now)}</span>
        </button>
      ))}
      <button type="button" className="cover-choice" data-add="" onClick={onAdd}>
        <span className="cover-choice-add">
          <Icon name="plus" size="md" />
        </span>
        <span>选择图片</span>
      </button>
    </div>
  );
}

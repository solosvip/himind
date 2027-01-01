// 知识库里用户自己改的，也记进撤销记录（undo 模块）：按 ⌘Z 撤最近一步，撤的就是提示条、更新记录上「撤回」的那一回。
// 提示条、更新记录里撤了的，从记录里拿掉，⌘Z 接着撤更早的一步；⌘Z 撤了的，原来那条提示条上再点一下什么都不做。
// AI 写的、别处改的不经过这扇窗口的 changeKnowledge，不归 ⌘Z 撤。
import type { Changed, KnowledgeChange, Result } from '../../bridge';
import { dropUndo, nameOf, recordUndo, type UndoEntry } from '../../undo';

export interface Noted {
  /** 提示条上「已撤销：」后面那半句；不写照改的是什么说（wordsOf） */
  label?: string | undefined;
  /** 和这一回算同一步：点一下改了几回的（几份一起移出、添一段再排到它该在的地方） */
  with?: string | undefined;
  /** ⌘Z 撤了以后页面自己要收拾的 */
  onBack?: () => void;
}

interface Step {
  /** 几回算一步，从早到晚 */
  turns: string[];
  entry: UndoEntry;
}

/** 还撤得了的：哪一回 → 它那一步 */
const steps = new Map<string, Step>();
/** 这扇窗口里撤过的 */
const gone = new Set<string>();

export const isUndone = (turn: string): boolean => gone.has(turn);

/** 提示条上「已撤销：」后面那半句；name 认得出的才写叫什么，在改以前问 */
export function wordsOf(change: KnowledgeChange, name: (id: string) => string | undefined): string {
  const called = (id: string | undefined) => {
    const lead = id === undefined ? undefined : name(id);
    return lead ? nameOf([{ lead }]) : '';
  };
  switch (change.op) {
    case 'edit':
      if (change.field === 'name' && 'text' in change) return `改名为${nameOf([{ lead: change.text }])}`;
      return change.field === 'mark' ? '修改标记' : '修改内容';
    case 'reset':
      return '恢复为 AI 写的内容';
    case 'star':
      return `${change.on ? '标星' : '取消星标'}${called(change.id)}`;
    case 'status':
      return '修改选题状态';
    case 'move':
      if (change.ids.length > 1) return `移动 ${change.ids.length} 页`;
      return `移动${called(change.ids[0]) || (change.ids[0]?.startsWith('n') ? '一页' : '一句')}`;
    case 'merge':
      return `合并${called(change.ids[0]) || '两页'}`;
    case 'apart':
      return '分开留着两页';
    case 'layout':
      return '换成新的排法';
    case 'order':
      return '调整段落先后';
    case 'place':
      return `归入${called(change.to) || '知识树'}`;
    case 'accept':
      return `新增主干${nameOf([{ lead: change.name }])}`;
    case 'create':
      return change.kind === 'paragraph' ? '添加一段' : `新增${change.kind === 'trunk' ? '主干' : '拆解方向'}${nameOf([{ lead: change.name }])}`;
    case 'remove':
      return change.id.startsWith('e') ? `移出知识库${called(change.id)}` : change.id.startsWith('p') ? '删除一段' : '移出待归类';
    case 'hide':
      return '移除相关资源';
    case 'forget':
      return '删除整理时的选择';
    case 'undo':
      return '撤回';
  }
}

/** 改成了以后记一笔；back 是撤回一回 */
export function noteChange(change: KnowledgeChange, { turn }: Changed, label: string, back: (turn: string) => Promise<Result<Changed>>, how: Noted): void {
  if (change.op === 'undo') return forget(change.turn);
  const same = how.with === undefined ? undefined : steps.get(how.with);
  if (same) {
    same.turns.push(turn);
    steps.set(turn, same);
    return;
  }
  const turns = [turn];
  const entry = recordUndo({
    label: how.label ?? label,
    items: [],
    steps: [],
    after: how.onBack,
    back: async () => {
      let kept = false;
      // 倒着撤：后做的先退回去。每撤成一回，forget 就把它从 turns 里拿走
      for (const one of [...turns].reverse()) {
        const done = await back(one);
        if (!done.ok) return done;
        kept ||= !!done.value.kept?.length;
      }
      return { ok: true, value: kept ? '之后改过的内容保持不变' : '' };
    },
  });
  if (entry) steps.set(turn, { turns, entry });
}

/** 这一回撤了：它那一步里别的几回还在的，⌘Z 只撤剩下的 */
function forget(turn: string): void {
  gone.add(turn);
  const step = steps.get(turn);
  if (!step) return;
  steps.delete(turn);
  step.turns.splice(step.turns.indexOf(turn), 1);
  if (step.turns.length === 0) dropUndo(step.entry);
}

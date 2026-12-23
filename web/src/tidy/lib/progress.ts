// 「整理」那一步做到哪了（备份整理第 05、06 张）：点「开始整理」时把改了的记给后台（立即删除的再叫后台马上删），后台照
// 「先恢复、再备份、最后删除」一件件做，网页每秒要一回备份的样子，照里面的 running（正在做哪一样）和 tidy（各剩几条）算三行各到哪了。
// 7 天后删的：这一回只记下期限，备份、删除到期了后台自己做，这两行写到时候怎么做。删不掉的（存储桶开了防删除）写后台说的原因，后台过一会儿再来。
// 做完重新列一回，恢复的几条成没成照列出来的算（后台的数里混着以前的）。只算，不碰界面。
import type { Backup, BackupRunning } from '../../bridge';
import type { MarkState } from '../../parts';

/** later：7 天后删除；now：立即删除 */
export type DropWhen = 'later' | 'now';

/** 点「开始整理」以后记下的：这一回要恢复几条、要删几条、怎么删；后台收下以后排着恢复的、等着删的各几条；
 *  没恢复成的照收下以前的数（failed），记决定那一下就被拒的（整条收藏放不回去）几条（refused）：它们也是这一回没成的 */
export interface Started {
  restore: number;
  erase: number;
  when: DropWhen;
  restoring: number;
  failed: number;
  refused: number;
  deleting: number;
}

/** 开始时记下。before 是记决定以前的样子（没拿到是 null）；leaving 是这一回改了的里面现在算没恢复成的几条（重试的、改了主意的），记决定以后不再算 */
export function startedFrom(plan: { restore: number; erase: number; when: DropWhen }, after: Backup, before: Backup | null, leaving: number): Started {
  const tidy = after.tidy;
  const now = tidy?.failed ?? 0;
  const failed = before ? Math.min(now, Math.max(0, (before.tidy?.failed ?? 0) - leaving)) : now;
  return { ...plan, restoring: tidy?.restoring ?? 0, failed, refused: now - failed, deleting: tidy?.deleting ?? 0 };
}

/** 一行：没有要做的（none）、等着（idle）、正在做（progress，value 是百分之几）、做完（done）、做完了有没成的（failed）、
 *  没做成、过一会儿后台再来的（attention：删不掉） */
export interface Step {
  state: 'none' | 'idle' | 'progress' | 'done' | 'failed' | 'attention';
  value: number;
  /** 恢复那一行：做好几条、没成几条 */
  count: number;
  failed: number;
}

export interface Progress {
  restore: Step;
  backup: Step;
  erase: Step;
  /** 三行都做完了（有没成的也算做完：没成的回「整理备份」里能重试） */
  done: boolean;
  /** 后台说的从备份恢复停下的原因（没连上、本机空间不足……） */
  message: string | null;
  /** 后台说的从备份删除没删成的原因（此位置不允许删除……） */
  eraseMessage: string | null;
}

/** 开始以后见过哪几样（备份做完、删除开始以后就看不到了，要记着） */
export type Seen = ReadonlySet<BackupRunning['phase']>;

const step = (state: Step['state'], value = 0, count = 0, failed = 0): Step => ({ state, value, count, failed });
const percent = (fraction: number) => Math.round(Math.max(0, Math.min(1, fraction)) * 100);

/** outcome：做完以后重新列出来的里面，这一回要恢复的有几条没成（还没列出来是 null，先照后台的数算） */
export function progressOf(started: Started, backup: Backup | null, seen: Seen, outcome: number | null = null): Progress {
  const tidy = backup?.tidy ?? null;
  const running = backup?.running ?? null;
  const restoring = tidy?.restoring ?? 0;
  const message = tidy?.message ?? null;
  const eraseMessage = tidy?.eraseMessage ?? null;

  // 恢复：后台照先定的先做，剩的那几条是这一回的；记决定时就被拒的一开始就算做过了（没成）
  let restore = step('none');
  if (started.restore) {
    const count = Math.min(started.restore, Math.max(0, started.restoring - restoring) + started.refused);
    if (restoring > 0) restore = running?.phase === 'restore' ? step('progress', (count / started.restore) * 100, count) : step('idle', 0, count);
    else {
      const failed = Math.min(started.restore, outcome ?? Math.max(0, (tidy?.failed ?? 0) - started.failed));
      restore = step(failed ? 'failed' : 'done', 100, started.restore - failed, failed);
    }
  }
  const restored = restore.state === 'none' || restore.state === 'done' || restore.state === 'failed';

  // 删除：7 天后删的这一回只记下期限，到时候后台自己备份、删（两行都不是这一回做的）；立即删的等等着删的少了这一回那几条
  let erase = step('none');
  let saved = step('none');
  if (started.erase && started.when === 'now') {
    const erased = (tidy?.deleting ?? 0) <= started.deleting - started.erase;
    const backingUp = running?.phase === 'snapshot' || running?.phase === 'upload';
    if (erased) erase = step('done', 100);
    else if (running?.phase === 'erase') erase = step('progress', percent(running.fraction));
    else erase = step(eraseMessage ? 'attention' : 'idle');
    if (erased || seen.has('erase') || running?.phase === 'erase') saved = step('done', 100);
    else if (backingUp && restored) saved = step('progress', running.phase === 'upload' ? percent(running.fraction) : 0);
    else saved = step('idle');
  }
  return { restore, backup: saved, erase, done: restored && (erase.state === 'none' || erase.state === 'done'), message, eraseMessage };
}

/** 状态标记画成什么（none 不画标记，画灰的序号） */
export const markOf = (one: Step): MarkState | null => (one.state === 'none' ? null : one.state);

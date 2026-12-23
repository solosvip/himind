// 「整理」那一步三行各到哪了（备份整理第 05、06 张）：照后台回的 running、tidy 算。
import { describe, expect, it } from 'vitest';
import type { Backup, BackupRunning, TidyCounts } from '../../bridge';
import { progressOf, startedFrom, type Seen, type Started } from './progress';

const counts = (more: Partial<TidyCounts> = {}): TidyCounts => ({
  only: 0, broken: 0, kept: 0, restoring: 0, failed: 0, deleting: 0, due: null, message: null, eraseMessage: null, ...more,
});
const backup = (tidy: Partial<TidyCounts> | null, running: Partial<BackupRunning> | null = null): Backup =>
  ({ tidy: tidy && counts(tidy), running: running && { destination: 'T7', fraction: 0, secondsLeft: null, ...running } }) as unknown as Backup;
const NONE: Seen = new Set();

describe('整理做到哪了', () => {
  it('开始时照后台回的记下排着几条（以前排着的也算在里面）；没成几条照记决定以前的，减去这一回重试、改了主意的', () => {
    const plan = { restore: 3, erase: 0, when: 'later' } as const;
    expect(startedFrom(plan, backup({ restoring: 5, failed: 1 }), backup({ restoring: 2, failed: 2 }), 1)).toEqual({
      restore: 3, erase: 0, when: 'later', restoring: 5, failed: 1, refused: 0, deleting: 0,
    });
    expect(startedFrom(plan, backup({ restoring: 5, failed: 1 }), null, 0).failed, '记决定以前的没拿到：照收下以后的').toBe(1);
  });

  it('记决定那一下就被拒的（整条收藏放不回去）：算这一回没成的，恢复那一行写没成几条（防：其实没恢复，写着已恢复）', () => {
    const started = startedFrom({ restore: 3, erase: 0, when: 'later' }, backup({ restoring: 2, failed: 1 }), backup({ failed: 0 }), 0);
    expect(started.refused).toBe(1);
    expect(progressOf(started, backup({ restoring: 1, failed: 1 }, { phase: 'restore' }), NONE).restore.count, '被拒的一开始就算做过了').toBe(2);
    expect(progressOf(started, backup({ failed: 1 }), NONE).restore).toEqual({ state: 'failed', value: 100, count: 2, failed: 1 });
  });

  it('做完重新列出来以后，几条没成照列出来的算（防：后台的数里混着别的回的）', () => {
    const started: Started = { restore: 4, erase: 0, when: 'later', restoring: 4, failed: 0, refused: 0, deleting: 0 };
    expect(progressOf(started, backup({ failed: 3 }), NONE, 2).restore).toEqual({ state: 'failed', value: 100, count: 2, failed: 2 });
    expect(progressOf(started, backup({ failed: 3 }), NONE, 0).restore.state).toBe('done');
  });

  it('恢复：正在取回写做好几条、百分之几；剩的没了是做完（防：后台还在取、页上已经说恢复完了）', () => {
    const started: Started = { restore: 4, erase: 0, when: 'later', restoring: 4, failed: 0, refused: 0, deleting: 0 };
    expect(progressOf(started, backup({ restoring: 3 }, { phase: 'restore' }), NONE).restore).toEqual({ state: 'progress', value: 25, count: 1, failed: 0 });
    expect(progressOf(started, backup({ restoring: 3 }, { phase: 'upload' }), NONE).restore.state, '后台在忙别的：等着').toBe('idle');
    const done = progressOf(started, backup(null), NONE);
    expect([done.restore, done.done]).toEqual([{ state: 'done', value: 100, count: 4, failed: 0 }, true]);
  });

  it('恢复完有没成的：写几条没成，也算做完（没成的回「整理备份」里重试）', () => {
    const started: Started = { restore: 4, erase: 0, when: 'later', restoring: 4, failed: 2, refused: 0, deleting: 0 };
    const progress = progressOf(started, backup({ failed: 3 }), NONE);
    expect([progress.restore, progress.done]).toEqual([{ state: 'failed', value: 100, count: 3, failed: 1 }, true]);
  });

  it('7 天后删：这一回只记期限，备份、删除两行都不是这一回做的（防：还没删，打着绿勾）', () => {
    const started: Started = { restore: 0, erase: 2, when: 'later', restoring: 0, failed: 0, refused: 0, deleting: 2 };
    const progress = progressOf(started, backup({ deleting: 2 }), NONE);
    expect([progress.restore.state, progress.backup.state, progress.erase.state, progress.done]).toEqual(['none', 'none', 'none', true]);
  });

  it('立即删：先恢复、再备份、最后删；等着删的少了这一回那几条才算删完（防：备份还没做完就说删完了）', () => {
    const started: Started = { restore: 1, erase: 2, when: 'now', restoring: 1, failed: 0, refused: 0, deleting: 3 };
    const at = (tidy: Partial<TidyCounts>, running: Partial<BackupRunning> | null, seen: Seen = NONE) => {
      const one = progressOf(started, backup(tidy, running), seen);
      return [one.restore.state, one.backup.state, one.erase.state, one.done];
    };
    expect(at({ restoring: 1, deleting: 3 }, { phase: 'restore' })).toEqual(['progress', 'idle', 'idle', false]);
    expect(at({ deleting: 3 }, { phase: 'upload', fraction: 0.5 })).toEqual(['done', 'progress', 'idle', false]);
    expect(at({ deleting: 3 }, { phase: 'erase', fraction: 0.2 })).toEqual(['done', 'done', 'progress', false]);
    expect(at({ deleting: 3 }, null, new Set(['erase'])), '删完了还没改账的那一下：备份已经做完').toEqual(['done', 'done', 'idle', false]);
    expect(at({ deleting: 1 }, null)).toEqual(['done', 'done', 'done', true]);
  });

  it('立即删、删不掉（存储桶开了防删除）：删除那一行标黄写原因，不算做完；恢复的原因和删除的原因各是各的', () => {
    const started: Started = { restore: 0, erase: 2, when: 'now', restoring: 0, failed: 0, refused: 0, deleting: 2 };
    const why = '「NAS」：此位置不允许删除文件，可能已开启防删除保护';
    const progress = progressOf(started, backup({ deleting: 2, eraseMessage: why }), new Set(['erase']));
    expect([progress.erase.state, progress.eraseMessage, progress.message, progress.done]).toEqual(['attention', why, null, false]);
  });

  it('后台说停下了的原因照写（没连上、本机空间不足）', () => {
    const started: Started = { restore: 1, erase: 0, when: 'later', restoring: 1, failed: 0, refused: 0, deleting: 0 };
    expect(progressOf(started, backup({ restoring: 1, message: '「T7」未连接，连接后接着恢复' }), NONE).message).toBe('「T7」未连接，连接后接着恢复');
  });
});

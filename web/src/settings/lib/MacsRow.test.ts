import { expect, test } from 'vitest';
import type { Backup, BackupDestination } from '../../bridge';
import { otherMac } from './MacsRow';

const place = (name: string, other: BackupDestination['other']): BackupDestination => ({
  id: name, kind: 'folder', name, location: `/Volumes/${name}/himind备份`, reachable: true, lastAt: null, lastResult: null, lastMessage: null,
  lastAdded: null, lastFiles: null, lastOkAt: null, stale: false, drill: null, oldPassword: false, other,
});
const backup = (...destinations: BackupDestination[]) => ({ destinations }) as Backup;

test('另一台 Mac 在写：写它叫什么、在哪几个位置；几个位置看到的不是同一台时说最近写的那台', () => {
  expect(otherMac(null)).toBeNull();
  expect(otherMac(backup(place('T7', null)))).toBeNull();
  const pro = { name: 'MacBook Pro', at: new Date('2026-12-15T01:00:00Z') };
  expect(otherMac(backup(place('T7', pro), place('NAS', null), place('OSS', pro)))).toEqual({ name: 'MacBook Pro', places: ['T7', 'OSS'] });
  const mini = { name: 'Mac mini', at: new Date('2026-12-15T02:00:00Z') };
  expect(otherMac(backup(place('T7', pro), place('NAS', mini)))).toEqual({ name: 'Mac mini', places: ['NAS'] });
});

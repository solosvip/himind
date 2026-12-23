import { describe, expect, it } from 'vitest';
import { addContextEntries, contextEntries } from './contextEntries';

const event = () => ({ nativeEvent: new Event('contextmenu') });

describe('右键时零件加的几项', () => {
  it('里面那层先加的排在前面，外面接右键的那层取得到', () => {
    const one = event();
    addContextEntries(one, [{ label: '看大图' }]);
    addContextEntries(one, [{ label: '下载视频' }]);
    expect(contextEntries(one).map((entry) => ('label' in entry ? entry.label : ''))).toEqual(['看大图', '下载视频']);
  });

  it('下一次右键是空的（防：上回图上的「看大图」带到在空白处点的右键里）', () => {
    addContextEntries(event(), [{ label: '看大图' }]);
    expect(contextEntries(event())).toEqual([]);
  });
});

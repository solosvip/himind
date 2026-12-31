import { expect, test } from 'vitest';
import pages from '../../../../app/Tests/Samples/AssistantPages.json';
import { ASSISTANT, INBOX, KB, PROMPTS, SETTINGS } from '../../nav';
import { settingsTab } from '../../settings';
import { sourceById } from '../../sources';

test('后台说的每一页窗口都去得了（防：两边写法不一样，说「打开备份设置」停在别的页）', () => {
  for (const { say, going } of pages) {
    const [source, ...path] = going.page;
    expect(sourceById(source!) !== undefined || [ASSISTANT, INBOX, KB, PROMPTS, SETTINGS].includes(source!), say).toBe(true);
    if (source === SETTINGS && path[0]) expect(settingsTab(path[0]).path, say).toEqual(path);
  }
});

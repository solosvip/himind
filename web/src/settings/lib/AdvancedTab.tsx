// 设置「高级」那一页（待定第 37 张，advanced.ts）：只给少数人用的功能。现在有导入旧推文（ImportGroup，从「资料库」挪过来）、
// 从 HiGitHub 导入（HiGitHubGroup，GitHub这条线第 06 张）；以后测试用的开关这类也放这里。最下面「隐藏高级设置」：收回去，回到设置的第一页（⌥⌘, 能再打开）。
import type { WindowShell } from '../../bridge';
import { Button } from '../../parts';
import { ADVANCED_KEY, textOf } from '../../shortcuts';
import { hideAdvanced } from './advanced';
import { Group, Row } from './Group';
import { HiGitHubGroup } from './HiGitHubGroup';
import { ImportGroup } from './ImportGroup';
import { TABS } from './tabs';

export function AdvancedTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  return (
    <>
      <ImportGroup shell={shell} online={online} />
      <HiGitHubGroup shell={shell} online={online} />
      <Group title="高级设置" data-group="高级设置">
        <Row label="隐藏「高级」页" desc={`可按 ${textOf(ADVANCED_KEY)} 再次打开`} data-row="隐藏高级设置">
          <Button size="sm" onClick={() => hideAdvanced(shell, TABS[0].name)}>
            隐藏
          </Button>
        </Row>
      </Group>
    </>
  );
}

// 设置「GitHub」（GitHub这条线第 15 张）：AI 提的标签和分类先在这里等确认，下面是标签表，两组共用一份数据，改了一处两处一起换；
// 再下面是停用着的分类（第 17 张），最底下是把已有的项目重新整理一遍（第 16 张）。
import type { WindowShell } from '../../bridge';
import { useProjectTags } from './projectTags';
import { ProposalsGroup } from './ProposalsGroup';
import { ReworkGroup } from './ReworkGroup';
import { ShelvedGroup } from './ShelvedGroup';
import { TagsGroup } from './TagsGroup';

export function GitHubTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { tags, remote, send } = useProjectTags(shell, online);
  const trouble = online === false ? '无法连接后台' : remote.state === 'error' ? `无法读取：${remote.message}` : null;
  return (
    <>
      <ProposalsGroup shell={shell} proposals={tags?.proposals ?? []} usage={tags?.usage ?? []} off={online === false} send={send} />
      <TagsGroup shell={shell} usage={tags?.usage} trouble={trouble} off={online === false || !tags} send={send} />
      <ShelvedGroup shell={shell} online={online} />
      <ReworkGroup shell={shell} online={online} />
    </>
  );
}

// 设置「统计」的「后台与备份」（统计页第 05 张，照用户看过的小样）：后台这次开了多久、最近 30 天自动重启几次；浏览器插件上次来说话；
// 上次备份。后台那一行照统计里的 service；插件、备份照设置里「收集」「备份」两页要的（useRemote 照名字共用一份，两处说的一样）。
// 开着时和统计一样一分钟再要一回，开了多久跟着走。写什么见 upkeepText.ts。
import type { LibraryStats, WindowShell } from '../../bridge';
import { Group, Row } from './Group';
import { NONE } from './StatsParts';
import { backupBrief, pluginBrief, restartsText, uptimeText, type Brief } from './upkeepText';
import { useRemote, valueOf } from './useRemote';

/** 开着时多久再要一回（毫秒），和统计一样 */
const EVERY = 60_000;

export function UpkeepGroup({ shell, online, stats }: { shell: WindowShell; online: boolean | null; stats: LibraryStats | null }) {
  const plugin = valueOf(useRemote('插件', () => shell.settings.plugin(), { online, every: EVERY }).remote) ?? null;
  const backup = valueOf(useRemote('备份', () => shell.backup.state(), { online, every: EVERY }).remote) ?? null;
  const service = stats?.service ?? null;
  const now = new Date();
  return (
    <Group title="后台与备份" data-group="后台与备份">
      <Line
        row="后台运行时间"
        brief={service && { value: uptimeText(service.startedAt, now), desc: { text: restartsText(service.restarts) } }}
      />
      <Line row="浏览器插件" brief={plugin && pluginBrief(plugin, now)} />
      <Line row="上次备份" brief={backup && backupBrief(backup, now)} />
    </Group>
  );
}

/** 一行：还没读到写「—」、不出小字 */
function Line({ row, brief }: { row: string; brief: Brief | null }) {
  return (
    <Row label={row} desc={brief?.desc && <span data-tone={brief.desc.tone}>{brief.desc.text}</span>} data-row={row}>
      <span className="set-val" data-tone={brief?.tone}>
        {brief?.value ?? NONE}
      </span>
    </Row>
  );
}

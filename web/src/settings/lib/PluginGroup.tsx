// 设置「收集」里 Chrome 插件那一页（第 21 张工单）：插件「保存一切」连没连上、上次存是什么时候。
// 连没连上照插件上次来说话的时间算（pluginState.ts）；开着这一页时隔一会儿问一次，插件连上、断开都跟着变。
// 插件自己的开关（推文上的保存按钮、存评论区）在插件那边，这一张不做；插件报到时说的版本写在「版本」那一行（插件跟着himind走第 02 张）。
// 没连上、要重装（不是从 himind 的插件文件夹装的）时那一行右边放「安装引导」，打开和第一次打开同一屏的安装引导（plugin-guide，第 04 张）。
// 能存哪些网站、打开就不就存在来源总表里（SourcesGroup）。
import { useState } from 'react';
import type { WindowShell } from '../../bridge';
import { Button, StatusMark } from '../../parts';
import { PluginGuide, pluginNeedsReinstall } from '../../plugin-guide';
import { Group, Row } from './Group';
import { pluginState, pluginVersion } from './pluginState';
import { useRemote, valueOf } from './useRemote';
import { useNow } from './useNow';

/** 开着这一页时隔多久问一次 */
const POLL = 5000;

export function PluginGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote } = useRemote('插件', () => shell.settings.plugin(), { online, every: POLL });
  const now = useNow(POLL);
  const [guide, setGuide] = useState(false);
  const status = valueOf(remote);
  const state = status ? pluginState(status, now) : null;
  const version = status && online !== false ? pluginVersion(status) : null;
  const desc =
    online === false
      ? '无法连接后台，无法显示插件的连接状态'
      : !state
        ? remote.state === 'error'
          ? `无法读取：${remote.message}`
          : '正在读取'
        : state.kind === 'never'
          ? '未安装'
          : state.note;
  const mark = online === false || !state ? 'idle' : state.kind === 'connected' ? 'done' : state.kind === 'away' ? 'attention' : 'idle';
  return (
    <>
      <Group title="插件" note="插件仅读取已打开页面上的内容，不在后台抓取，也不会操作你的账号。" data-group="插件">
        <div className="set-row" data-two="" data-row="插件" data-state={state?.kind}>
          <StatusMark state={mark} />
          <div className="set-text">
            <div className="set-label">Chrome 插件「保存一切」</div>
            <div className="set-desc">{desc}</div>
          </div>
          {state && state.kind !== 'connected' && (
            <div className="set-end">
              <Button size="sm" variant={state.kind === 'never' ? 'primary' : 'secondary'} onClick={() => setGuide(true)}>
                安装引导
              </Button>
            </div>
          )}
        </div>
        {version && (
          <Row label="版本" desc={version.note ?? undefined} data-row="版本">
            <span className="set-val">{version.value}</span>
            {status && pluginNeedsReinstall(status) && (
              <Button size="sm" variant="primary" onClick={() => setGuide(true)}>
                安装引导
              </Button>
            )}
          </Row>
        )}
      </Group>
      {guide && <PluginGuide shell={shell} finish="完成" onDone={() => setGuide(false)} />}
    </>
  );
}

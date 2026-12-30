// 设置「给其他 AI 用」最上面那一组「收藏、知识库和提示词」（知识库第 07 张、提示词第 09 张；后台 Reading/、Window/ReadingRoutes.swift）：
// 「允许其他 AI 查阅」（默认关），打开后多两行：「允许其他 AI 存入」（另一个开关，默认也关）；
// 「接入说明」：复制了发给要接入的 AI，由它自己装好。地址和密钥都在说明里，不另列；
// 哪个 AI 拿去用，himind 不管也不列（用户 2026-12-25 定）。说明里有密钥：点「复制」时才问后台要，网页不存。
// 后台连不上时开关、按钮点不了，样子照上次读到的画。
import { useState } from 'react';
import type { ReadingChange, WindowShell } from '../../bridge';
import { Button, showToast, Switch } from '../../parts';
import { Group, Row } from './Group';
import { useRemote, valueOf } from './useRemote';

export const READERS_TITLE = '收藏、知识库和提示词';
const NOTE = '支持 MCP 的 AI 工具都可以接入，himind 窗口关闭时也能使用。仅限这台 Mac 访问；AI 读到的内容会发送给它的服务商。拆进知识库时，使用你为「知识库拆解」选择的模型。不想提供的内容，可在它的右键菜单中选择「不给其他 AI 看」。';

export function ReadersGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote(READERS_TITLE, () => shell.settings.reading(), { online });
  const reading = valueOf(remote);
  const [busy, setBusy] = useState(false);
  const off = busy || online === false || reading === undefined;
  const failed = (message: string, offline: boolean) => showToast(offline ? '无法连接后台，操作未完成' : `操作失败：${message}`, { icon: 'alert' });

  const change = async (change: ReadingChange) => {
    setBusy(true);
    const result = await shell.settings.changeReading(change);
    setBusy(false);
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    set(result.value);
  };
  const copy = async () => {
    setBusy(true);
    const result = await shell.settings.readingGuide();
    setBusy(false);
    if (!result.ok) return failed(result.message, result.reason === 'offline');
    shell.copyText(result.value);
    showToast('已复制接入说明', { icon: 'copy' });
  };

  const taken = reading?.on && reading.error;
  const desc = !reading
    ? remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取'
    : taken ? '服务端口已被其他程序占用，暂时无法连接'
    : reading.on ? '可以搜索和阅读，不能修改或删除' : '关闭时，其他 AI 无法查阅任何内容';
  return (
    <Group title={READERS_TITLE} note={NOTE} data-group={READERS_TITLE}>
      <Row label="允许其他 AI 查阅" desc={taken ? <span data-tone="error">{desc}</span> : desc} data-row="查阅">
        <Switch checked={reading?.on ?? false} label="允许其他 AI 查阅" disabled={off} onChange={(on) => void change({ on })} />
      </Row>
      {reading?.on && (
        <Row
          label="允许其他 AI 存入"
          desc={reading.saving ? '可以存入网址和文档、拆进知识库、向主题页补充说法；新开对话后生效' : '关闭时，其他 AI 只能查阅，不能存入内容'}
          data-row="存入"
        >
          <Switch checked={reading.saving} label="允许其他 AI 存入" disabled={off} onChange={(saving) => void change({ saving })} />
        </Row>
      )}
      {reading?.on && (
        <Row label="接入说明" desc="复制后发送给要接入的 AI，由它完成安装" data-row="接入说明">
          <Button size="sm" disabled={off} onClick={() => void copy()}>复制</Button>
        </Row>
      )}
    </Group>
  );
}

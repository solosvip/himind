// 设置的「资料库」页（第 21 张工单）：资料库文件夹在哪、在访达中显示、各部分占多少空间；
// 导入旧推文（第 35 张工单，ImportGroup）；导出放哪（下载与导出，ExportPlaceGroup）。
// 「更改」（把资料库搬到别处）不在这一张：这一页只说在哪。
// 已用空间（第 1 段第 46 张）：大的资料库数一遍要几分钟，后台先给上回数的、在后台重数；这时写着几分钟前数的、正在重数，数完换成新的（useStorage）。
import { useState } from 'react';
import type { Storage, StoragePart, WindowShell } from '../../bridge';
import { Button, showToast } from '../../parts';
import { ExportPlaceGroup } from './ExportPlaceGroup';
import { ImportGroup } from './ImportGroup';
import { Group, Row } from './Group';
import { agoText, sizeText } from '../../shared';
import { useRemote, valueOf, type RemoteHandle } from './useRemote';
import { useStorage } from './useStorage';

/** 分段条和下面的说明：按这个顺序、这样叫；模型和运行环境合成「本地模型」一段 */
const LEGEND: readonly { key: string; name: string; parts: StoragePart[] }[] = [
  { key: 'items', name: '收藏（正文、图片、视频）', parts: ['items'] },
  { key: 'database', name: '数据库', parts: ['database'] },
  { key: 'cache', name: '缓存', parts: ['cache'] },
  { key: 'models', name: '本地模型', parts: ['models', 'runtimes'] },
  { key: 'other', name: '其他', parts: ['other'] },
];

export function LibraryTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const storage = useStorage(shell, online);
  return (
    <>
      <LibraryFolder shell={shell} online={online} storage={storage} />
      <ExportPlaceGroup />
      {/* 导入旧推文挪进了「高级」（待定第 37 张）：正在导时这里照样写进度，免得看不到 */}
      <ImportGroup shell={shell} online={online} onlyRunning />
    </>
  );
}

function LibraryFolder({ shell, online, storage }: { shell: WindowShell; online: boolean | null; storage: RemoteHandle<Storage> }) {
  const library = useRemote('资料库', () => shell.settings.library(), { online });
  const [revealing, setRevealing] = useState(false);
  const path = valueOf(library.remote)?.path;
  const answer = valueOf(storage.remote);
  /** 一回都没数过、还没数完时后台给的是空的：照「正在数」说 */
  const used = answer?.measuredAt ? answer : null;

  const reveal = async () => {
    setRevealing(true);
    const result = await shell.settings.revealLibrary();
    setRevealing(false);
    if (!result.ok) showToast(`无法在访达中显示：${result.message}`, { icon: 'alert' });
  };

  const shown = used
    ? LEGEND.map((entry) => ({ ...entry, bytes: used.parts.filter((part) => entry.parts.includes(part.name)).reduce((sum, part) => sum + part.bytes, 0) }))
    : [];
  const storageNote =
    storage.remote.state === 'loading' || (answer && !used) ? '正在计算' : storage.remote.state === 'error' && !used ? `无法计算：${storage.remote.message}` : null;
  return (
    <Group
      title="资料库文件夹"
      note="每条收藏对应一个文件夹，正文为 Markdown 文件，可直接交给 AI 读取；更换电脑时拷贝整个文件夹即可。"
      data-group="资料库文件夹"
    >
      <Row
        label="位置"
        desc={<span className="set-mono">{path ?? (library.remote.state === 'error' ? `无法读取：${library.remote.message}` : '正在读取')}</span>}
        data-row="位置"
      >
        <Button size="sm" busy={revealing} disabled={!path || online === false} onClick={() => void reveal()}>
          在访达中显示
        </Button>
      </Row>
      <div className="set-store" data-row="已用空间">
        <div className="set-store-top">
          <span className="set-label">已用空间</span>
          <span className="set-val">{used ? sizeText(used.total) : storageNote}</span>
        </div>
        <div className="set-store-bar" role="img" aria-label={used ? shown.map((part) => `${part.name} ${sizeText(part.bytes)}`).join('，') : (storageNote ?? '')}>
          {shown
            .filter((part) => part.bytes > 0)
            .map((part) => (
              <i key={part.key} data-part={part.key} style={{ flexGrow: Math.max(part.bytes, used!.total * 0.01) }} />
            ))}
        </div>
        {used && (
          <ul className="set-store-legend">
            {shown.map((part) => (
              <li key={part.key}>
                <i data-part={part.key} />
                {part.name}
                <b>{part.key === 'models' && part.bytes === 0 ? '未下载' : sizeText(part.bytes)}</b>
              </li>
            ))}
          </ul>
        )}
        {used?.measuring && used.measuredAt && <p className="set-desc" data-note="重数">{`${agoText(used.measuredAt, new Date())}的结果，正在重新计算`}</p>}
        {storage.remote.state === 'error' && used && <p className="set-desc">{`重新计算失败：${storage.remote.message}，显示的是上次的结果`}</p>}
      </div>
    </Group>
  );
}

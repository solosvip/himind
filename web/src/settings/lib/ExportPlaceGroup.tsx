// 设置「资料库」里「导出」一组（下载与导出「导出放哪」，2026-12-05 用户看过小样，照 Safari 设置里「文件下载位置」那样一个下拉框）：
// 导出到「下载」文件夹（默认）、换过的文件夹、每次询问、其他文件夹（弹选文件夹的面板，选了就换成它，点取消照旧；小样写「其他…」，
// 界面文字不带省略号，2026-12-01 用户定）。
// 只管「导出」：存到电脑上的其他位置，资料库不变；「下载」是存进资料库，在上面「下载媒体」一组。记在哪见 media-files 的 exportPlace.ts。
import { folderName, folderPath, placeExport, setExportSetting, useExportSetting } from '../../media-files';
import { Select } from '../../parts';
import { Group, Row } from './Group';

type Choice = 'folder' | 'downloads' | 'ask' | 'other';

export function ExportPlaceGroup() {
  const place = useExportSetting();
  const custom = place.folder !== '';
  const value: Choice = place.ask ? 'ask' : custom ? 'folder' : 'downloads';
  const options: { value: Choice; label: string }[] = [
    ...(custom ? [{ value: 'folder' as const, label: folderName(place.folder) }] : []),
    { value: 'downloads', label: '下载' },
    { value: 'ask', label: '每次询问' },
    { value: 'other', label: '其他文件夹' },
  ];
  const choose = async (next: Choice) => {
    if (next === 'ask') return setExportSetting({ ask: true, folder: place.folder });
    if (next === 'downloads') return setExportSetting({ ask: false, folder: '' });
    if (next === 'folder') return setExportSetting({ ask: false, folder: place.folder });
    const picked = await placeExport('setting');
    if (picked) await setExportSetting({ ask: false, folder: picked.downloads ? '' : picked.path });
  };
  const where = custom ? `「${folderName(place.folder)}」（${folderPath(place.folder)}）` : '「下载」文件夹';
  const desc = place.ask ? '每次导出时选择存放的位置' : `导出的文件直接存进${where}`;
  return (
    <Group title="导出" note="导出是把图片、视频、文档另存到电脑上的其他位置，资料库不变。" data-group="导出">
      <Row label="导出到" desc={desc} data-row="导出到">
        <Select value={value} options={options} label="导出到" className="set-pick" onChange={(next) => void choose(next)} />
      </Row>
    </Group>
  );
}

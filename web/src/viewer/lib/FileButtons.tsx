// 看大图右上角的「下载」「导出」两颗（下载与导出第 03 张，小样用户看过）。下载＝存进资料库，导出＝存到电脑上的其他位置。
// 下载好了的那颗换成勾，位置不动（翻图时按钮不跳），点勾出「删除已下载的图片」；排着、正在下的灰着。
// 导出图片出 WebP、PNG 两种，动图直接导成 MP4（导到哪、提示条怎么说在 saveImage.ts）。
// 认不出是资料库里哪个文件的（公众号原版、小红书的图）只有导出那一颗；原网站已经拿不到了的、没打开的灰着。
import type { Shell } from '../../bridge';
import { Icon } from '../../icons';
import { downloadFile, removeFile, useFileState } from '../../media-files';
import { openMenu } from '../../parts';
import { saveEntries, saveImage } from './saveImage';
import type { ViewImage } from './viewerModel';

export function FileButtons({ shell, image, off, onGone }: { shell: Shell; image: ViewImage; off: boolean; onGone(): void }) {
  const file = image.file;
  const [state, setState] = useFileState(shell, file, file?.state ?? 'remote');
  const name = image.clip ? '动图' : '图片';
  const done = state === 'done';
  const download = async () => {
    if (!file) return;
    setState('pending');
    await downloadFile(shell, file, name);
  };
  const remove = async () => {
    if (file && (await removeFile(shell, file, name))) setState('remote');
  };
  return (
    <>
      {file && (
        <button
          type="button"
          className="qv-btn part-focus"
          data-act="download"
          data-state={state}
          aria-label={done ? `${name}已下载` : state === 'pending' ? '正在下载' : `下载${name}`}
          aria-haspopup={done ? 'menu' : undefined}
          data-tip={done ? '已下载到资料库' : state === 'pending' ? '正在下载' : `下载${name}`}
          disabled={off || state === 'pending' || state === 'gone'}
          onClick={(event) => {
            if (done) openMenu(event.currentTarget, [{ label: `删除已下载的${name}`, icon: 'trash', onSelect: () => void remove() }], { align: 'end' });
            else void download();
          }}
        >
          <Icon name={done ? 'checkCircle' : 'download'} size="lg" />
        </button>
      )}
      <button
        type="button"
        className="qv-btn part-focus"
        data-act="export"
        aria-label={`导出${name}`}
        aria-haspopup={image.clip ? undefined : 'menu'}
        data-tip={`导出${name}`}
        disabled={off}
        onClick={(event) => {
          if (image.clip) void saveImage(shell, image, 'mp4', onGone);
          else openMenu(event.currentTarget, saveEntries(shell, image, onGone), { align: 'end' });
        }}
      >
        <Icon name="export" size="lg" />
      </button>
    </>
  );
}

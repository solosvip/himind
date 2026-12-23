// 原版里只在备份里的图（待定第 154 张，照用户在小样里选的「每张图上一颗」）：框里那一段让这几张照原图大小占好位置、说出在哪
// （frameLost.ts），这里在每一块上盖一张替换图：「本机文件已丢失」，下面一颗「从备份恢复」。和推文详情同一套零件（RestoreAction）：
// 点了在恢复、备份硬盘没连上写等着、没成写原因加重试；一篇的几张是一起定、一起取回来的，点哪一颗都一样，几颗跟着一起变。
// 盖在框上面、照框里说的位置摆：框变宽变窄、前面的图下好了往下挪，框里再说一回，这里跟着挪。
// 放不下字和按钮的小图（小图标、细分隔线）只铺一块浅灰，不写字；取回来了、框里还在载入的也只留这一块，框说载入了才拿掉（不露空白）。
import type { CSSProperties } from 'react';
import type { DetailBackup } from '../../bridge';
import { RestoreAction } from '../../media-files';
import { LOCAL_LOST_LABEL, Picture } from '../../parts';
import type { PageLost } from './pageMessages';

/** 替换图上放得下一行字和一颗小按钮的最小块（像素）：再小只铺浅灰 */
const ROOM_WIDTH = 140;
const ROOM_HEIGHT = 88;

export function LostImages({ item, backup, lost }: { item: number; backup: DetailBackup | null; lost: readonly PageLost[] }) {
  if (lost.length === 0) return null;
  return (
    <div className="original-lost">
      {lost.map(({ name, box }, index) => {
        // 取回来了、框里还在载入的（名单里已经没了）：只留一块底，等框说载入了再拿掉
        const listed = !!backup && (backup.images.includes(name) || !!backup.pages?.includes(name));
        const roomy = listed && box.width >= ROOM_WIDTH && box.height >= ROOM_HEIGHT;
        const place = { '--lost-l': `${box.left}px`, '--lost-t': `${box.top}px`, '--lost-w': `${box.width}px`, '--lost-h': `${box.height}px` };
        return (
          <Picture
            key={`${index}-${name}`}
            className="original-lost-image"
            style={place as CSSProperties}
            src={null}
            lostLabel={roomy ? LOCAL_LOST_LABEL : undefined}
            action={roomy && backup ? <RestoreAction item={item} backup={backup} /> : undefined}
          />
        );
      })}
    </div>
  );
}

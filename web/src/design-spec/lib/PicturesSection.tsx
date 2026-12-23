// 头像和图片：照片头像五档大小、没照片时的单字头像（六种底色）、照片下不成换成单字、没有作者的图标块（五档）；图片还没有、下好了淡入、下不成都露浅灰底；
// 按意思搜命中的那张图描一圈强调色（sh-hit，搜索第 07 张）
import type { Item } from '../../bridge';
import { PhotoCard, type RowActions } from '../../item-list';
import { Avatar, ListRow, Picture } from '../../parts';
import { Row, Section } from './Section';

/** 这一页上的示意图：一张斜着从亮到暗的渐变（不连网、不写字，截图对比不受影响） */
const sample = (from: string, to: string, width = 160, height = 90) => {
  const stops = `<stop offset="0" stop-color="${from}"/><stop offset="1" stop-color="${to}"/>`;
  const drawing = `<defs><linearGradient id="g" x2="1" y2="1">${stops}</linearGradient></defs><rect width="${width}" height="${height}" fill="url(#g)"/>`;
  return `data:image/svg+xml;utf8,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}">${drawing}</svg>`)}`;
};
const COOL = ['#B9C7D8', '#5E6F86'] as const; // 样式例外：示意图片的内容，不是界面颜色
const WARM = ['#E3D3C2', '#8E6E58'] as const; // 样式例外：示意图片的内容，不是界面颜色
const PHOTO = sample(...COOL);
const WIDE = sample(...WARM);
const BROKEN = 'data:image/png;base64,broken';

/** 图片墙的几张：平常的、标过星的、动图、特别扁的（垫到能点的高） */
const photo = (id: number, lead: string, width: number, height: number, [from, to]: readonly [string, string], starred = false): Item => ({
  id, source: 'image', url: '', authorId: '', authorHandle: '', authorName: '', avatar: null, lead, stats: null, savedAt: new Date(0), publishedAt: new Date(0),
  read: true, starred, trashed: false, categories: [], needsCompletion: false,
  media: [{ kind: 'image', width, height, thumb: sample(from, to, width, height) }],
});
const PHOTOS = [
  ['photo-starred', photo(2, '旧书封面.jpg', 300, 400, WARM, true)],
  ['photo-flat', photo(4, '全景长卷.jpg', 4000, 300, WARM)],
  ['photo-plain', photo(1, '山里的清晨.jpg', 400, 300, COOL)],
  ['photo-gif', photo(3, '转圈动图.gif', 300, 300, COOL)],
] as const;

/** 这一页只看样子：卡片上的按钮点了不做事 */
const idle = () => {};
const IDLE: RowActions = {
  star: idle, file: idle, more: idle, author: idle, video: async () => null, restore: idle, purge: idle,
};

const SIZES = ['xs', 'sm', 'md', 'lg', 'xl'] as const;
const NAMES = ['工具箱阿木', 'Prompt Lab', '设计周刊', 'Ann Lee', '小林', 'dev_notes'];

export function PicturesSection() {
  return (
    <Section id="pictures" title="头像和图片" note="图片第一次出现时淡入，同一张再出现不再淡入；还没有、下不成的露浅灰底；按意思搜命中的那张描一圈强调色。头像没照片时用单字头像，同一个人永远是同一种底色；没有作者的放方一点的图标块。">
      <Row name="头像：照片">
        {SIZES.map((size) => (
          <Avatar key={size} src={PHOTO} name="工具箱阿木" size={size} data-part={`avatar-photo-${size}`} />
        ))}
      </Row>
      <Row name="头像：没照片">
        {NAMES.map((name) => (
          <Avatar key={name} src={null} name={name} size="md" data-part="avatar-mono" />
        ))}
        <Avatar src={null} name="设计周刊" size="xl" data-part="avatar-mono-xl" />
      </Row>
      <Row name="头像：照片下不成">
        <Avatar src={BROKEN} name="下不成" size="md" data-part="avatar-broken" />
      </Row>
      <Row name="头像：没有作者">
        {SIZES.map((size) => (
          <Avatar key={size} src={null} name="" icon="link" size={size} data-part={`avatar-icon-${size}`} />
        ))}
      </Row>
      <Row name="图片">
        <Picture className="ds-picture" src={WIDE} data-part="picture-shown" />
        <Picture className="ds-picture" src={null} data-part="picture-empty" />
        <Picture className="ds-picture" src={BROKEN} data-part="picture-broken" />
      </Row>
      <Row name="图片：按意思搜命中的">
        <Picture className="ds-picture" src={PHOTO} hit data-part="picture-hit" />
      </Row>
      <Row name="图片墙">
        <ol className="ds-photos">
          {PHOTOS.map(([part, item]) => (
            <ListRow key={part} className="note-card photo-card" data-part={part}>
              <PhotoCard item={item} actions={IDLE} />
            </ListRow>
          ))}
        </ol>
      </Row>
    </Section>
  );
}

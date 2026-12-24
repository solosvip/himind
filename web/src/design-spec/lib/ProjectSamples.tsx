// 设计规范页上 GitHub 墙的几张（GitHub这条线第 03 张）：有封面的、没有封面画星图的（颜色照分类）、没归类也没写简介的（灰的）。
import type { Item } from '../../bridge';
import { ProjectCard, type RowActions } from '../../item-list';
import { ListRow, tokenPx } from '../../parts';

type Sample = readonly [part: string, name: string, line: string, language: string | null, stars: number, category: string | null];

const SAMPLES: readonly Sample[] = [
  ['project-cover', 'sitebloom', '粘一个网址，把网页复刻成能接着改的代码', 'TypeScript', 18400, '设计与创作'],
  ['project-chart', 'keyring-cli', '在终端里管密码和密钥，每次改动都有记录', 'Rust', 3800, '安全与隐私'],
  ['project-bare', 'pebble-works', '', null, 458, null],
];

const itemOf = ([part, name, line, language, stars]: Sample, id: number, cover: string): Item => ({
  id, source: 'github', sourceId: String(910_000_000 + id), url: '', authorId: '', authorHandle: 'made-up-owner', authorName: 'made-up-owner', avatar: null,
  lead: name, article: { title: name, summary: line, where: language, generating: false }, stats: { replies: null, reposts: null, likes: stars, views: null },
  savedAt: new Date(0), publishedAt: new Date(0), read: true, starred: false, trashed: false, categories: [], needsCompletion: false,
  media: part === 'project-cover' ? [{ kind: 'image', width: 1280, height: 640, thumb: cover }] : [],
});

export function ProjectSamples({ now, actions, cover }: { now: Date; actions: RowActions; cover: string }) {
  const width = tokenPx('--project-col-min');
  return (
    <ol className="ds-projects">
      {SAMPLES.map((sample, i) => {
        const [part, , , , , name] = sample;
        const category = name === null ? undefined : { id: i, name, initials: '', icon: null, parent: null, path: name };
        return (
          <ListRow key={part} className="note-card" data-part={part} style={{ width }}>
            <ProjectCard item={itemOf(sample, i, cover)} now={now} actions={actions} category={category} width={width} />
          </ListRow>
        );
      })}
    </ol>
  );
}

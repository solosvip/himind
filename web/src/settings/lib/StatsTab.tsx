// 设置的「统计」页（统计页第 01～05 张，待定第 34 张，照用户看过的小样）：收了多少——各时间段、最近 30 天、各来源、整理、
// 收藏最多的作者；图片、动图、视频、头像各存了几个、占多大、还有几个没下、几个下不成。
// 只读，数都是后台照资料库现数的（不含废纸篓，「整理」的废纸篓那一格除外）；开着时一分钟再要一回，新存的跟上。
// 媒体占多大照「已用空间」（和资料库页共用一份，useStorage）：后台挨个文件数，数完才有，没数完那一格写「—」。
// AI 处理（第 03 张）：视频转写、校对、翻译、语义搜索索引各做好了几个，语义搜索没开写「未打开」。
// 知识库（知识库第 08 张）：几个主题、条目、几项待归类，向 AI 提问几次、花了多少；一次都没拆过时没有这一组。
// 占用空间（第 04 张，SpaceGroup）：资料库各部分多大、盘还剩多少，和媒体共用同一份「已用空间」。
// 后台与备份（第 05 张，UpkeepGroup）：后台开了多久、最近自动重启几次，插件上次来说话，上次备份。
import { STATS_DAYS, type LibraryStats, type StatsKnowledge, type Storage, type WindowShell } from '../../bridge';
import { Group, Row } from './Group';
import { SpaceGroup } from './SpaceGroup';
import { UpkeepGroup } from './UpkeepGroup';
import { AuthorLine, DayChart, NONE, Table, TableRow, Tiles } from './StatsParts';
import { askedNote, costText, indexNote, mediaLines, meterShares, numberText, sourceLines, transcribeNote } from './statsText';
import { useRemote, valueOf } from './useRemote';
import { useStorage } from './useStorage';
import './stats.css';

/** 开着时多久再要一回（毫秒） */
const EVERY = 60_000;

export function StatsTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote } = useRemote('统计', () => shell.stats.read(), { online, every: EVERY });
  const stats = valueOf(remote) ?? null;
  const used = useStorage(shell, online);
  const storage = valueOf(used.remote) ?? null;
  const note = online === false ? '无法连接后台' : remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取';
  const saved = stats?.saved;
  const tidy = stats?.tidy;
  return (
    <>
      <Group title="收藏" note="不含废纸篓中的内容。每周从周一开始计算。" data-group="收藏">
        <Tiles
          data-row="收藏"
          tiles={[
            { label: '全部', value: saved?.all ?? null },
            { label: '今年', value: saved?.year ?? null },
            { label: '本月', value: saved?.month ?? null },
            { label: '本周', value: saved?.week ?? null },
            { label: '今天', value: saved?.today ?? null },
          ]}
        />
        <DayChart days={stats?.days ?? null} count={STATS_DAYS} note={note} />
      </Group>
      {stats && stats.sources.length > 0 && <Sources stats={stats} />}
      <Group title="整理" data-group="整理">
        <Tiles
          data-row="整理"
          tiles={[
            { label: '未读', value: tidy?.unread ?? null },
            { label: '标星', value: tidy?.starred ?? null },
            { label: '尚未归类', value: tidy?.unsorted ?? null },
            { label: '废纸篓', value: tidy?.trashed ?? null },
            { label: '分类', value: tidy?.categories ?? null },
            { label: '作者', value: tidy?.authors ?? null },
          ]}
        />
      </Group>
      {stats && stats.topAuthors.length > 0 && <TopAuthors stats={stats} />}
      <Media stats={stats} storage={storage} />
      <Processing stats={stats} />
      {stats?.knowledge && <Knowledge knowledge={stats.knowledge} />}
      <SpaceGroup shell={shell} online={online} storage={used} />
      <UpkeepGroup shell={shell} online={online} stats={stats} />
    </>
  );
}

function Sources({ stats }: { stats: LibraryStats }) {
  return (
    <Group title="来源" data-group="来源">
      <Table head={['今天', '本周', '本月', '全部']}>
        {sourceLines(stats).map(({ id, icon, name, saved }) => (
          <TableRow key={id} data-row={id} icon={icon} name={name} cells={[saved.today, saved.week, saved.month, saved.all]} strong={3} />
        ))}
      </Table>
    </Group>
  );
}

/** 升级前数的「已用空间」没分开数媒体（空的）：等后台重数完再写多大 */
function Media({ stats, storage }: { stats: LibraryStats | null; storage: Storage | null }) {
  const sizes = storage?.measuredAt && storage.media.length > 0 ? storage.media : null;
  const month = stats?.media?.videosThisMonth;
  return (
    <Group title="媒体" note={MEDIA_NOTE} data-group="媒体">
      <Table head={['已储存', '占用空间', '未下载', '无法访问']}>
        {mediaLines(stats?.media ?? null, sizes).map(({ id, name, cells }) => (
          <TableRow key={id} data-row={id} name={name} cells={cells} strong={0} />
        ))}
      </Table>
      <Row label="本月下载的视频" data-row="本月视频">
        <span className="set-val">{month === undefined ? NONE : `${numberText(month)} 个`}</span>
      </Row>
    </Group>
  );
}

const MEDIA_NOTE =
  '图片包括文章插图和视频封面。未下载：只记下了原地址，或正在等待下载；无法访问：原网站已无法获取，或下载出错。' +
  '个数不含废纸篓中的内容，占用空间是此 Mac 上实际占用的磁盘空间。';

/** 还没读到、旧后台不写时四行都写「—」，没有小字 */
function Processing({ stats }: { stats: LibraryStats | null }) {
  const ai = stats?.ai ?? null;
  const count = (value: number | undefined, unit: string) => (value === undefined ? NONE : `${numberText(value)} ${unit}`);
  const semantic = ai?.semantic ?? null;
  return (
    <Group title="AI 处理" note={PROCESSING_NOTE} data-group="AI 处理">
      <Row label="视频转写" desc={ai ? transcribeNote(ai) : null} data-row="视频转写">
        <span className="set-val">{count(ai?.transcribed, '个')}</span>
      </Row>
      <Row label="校对" data-row="校对">
        <span className="set-val">{count(ai?.proofread, '个')}</span>
      </Row>
      <Row label="翻译" data-row="翻译">
        <span className="set-val">{count(ai?.translated, '条')}</span>
      </Row>
      <Row label="语义搜索索引" desc={semantic ? indexNote(semantic) : ai ? '在「AI 功能」中为语义搜索选择模型后开始建立' : null} data-row="语义搜索索引">
        <span className="set-val">{semantic ? count(semantic.indexed, '条') : ai ? '未打开' : NONE}</span>
      </Row>
    </Group>
  );
}

const PROCESSING_NOTE = '不含废纸篓中的内容。校对指视频文字的校对稿；翻译按条计，正文或视频文字翻成中文的都算。';

/** 主题、条目、待归类和左栏「知识库」里写的是同一个数 */
function Knowledge({ knowledge }: { knowledge: StatsKnowledge }) {
  const { topics, trunks, entries, items, waiting, asks, cost } = knowledge;
  return (
    <Group title="知识库" data-group="知识库">
      <Row label="主题" desc={topics > 0 ? `分在 ${numberText(trunks)} 个主干下` : null} data-row="主题">
        <span className="set-val">{numberText(topics)} 个</span>
      </Row>
      <Row label="条目" desc={entries > 0 ? `从 ${numberText(items)} 条收藏中拆出` : null} data-row="条目">
        <span className="set-val">{numberText(entries)} 个</span>
      </Row>
      <Row label="待归类" data-row="待归类">
        <span className="set-val">{numberText(waiting)} 项</span>
      </Row>
      <Row label="向 AI 提问" desc={askedNote(knowledge)} data-row="向 AI 提问">
        <span className="set-val">{numberText(asks)} 次</span>
      </Row>
      {cost !== null && (
        <Row label="费用" desc="仅统计接口报告的费用，使用订阅的不计" data-row="费用">
          <span className="set-val">{costText(cost)}</span>
        </Row>
      )}
    </Group>
  );
}

function TopAuthors({ stats }: { stats: LibraryStats }) {
  const shares = meterShares(stats.topAuthors.map((one) => one.author.count));
  return (
    <Group title="收藏最多的作者" data-group="作者">
      {stats.topAuthors.map(({ source, author }, index) => (
        <AuthorLine key={`${source}/${author.id}`} avatar={author.avatar} name={author.name} count={author.count} share={shares[index] ?? 0} />
      ))}
    </Group>
  );
}

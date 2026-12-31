// 设置有哪几页（DESIGN.md「八、零件」设置一节）：名字、图标、一句话、搜索用的词、在侧栏哪一组。
// 按想干什么分（界面整理第 07 张，2026-12-22 用户定）：收进来（怎么把内容存进来）、沉淀（存下以后怎么整理、放哪）、
// 发出去（给别的 AI 用）、himind（这个应用自己）。侧栏照这份分组列出来，带组名；搜设置时只列找到的几页、不带组名。
// 以后加一页＝在这里加一行，再在 SettingsPage 里接上它的内容。改了页名，旧名字写进 was：后退、别处跳来、记着旧名字搜的都还到得了。
// 第一次打开设置到最上面那一页。
// 快捷键按「?」直接打开（openShortcuts.ts）。「高级」（待定第 37 张）排在最下面，平常藏着：⌥⌘, 打开过才列（advanced.ts）。
import type { IconName } from '../../icons';
import { ADVANCED, advancedShown } from './advanced';

/** 「快捷键」那一页的名字（下面那一行、地址、「?」都用它） */
export const SHORTCUTS = '快捷键';

export type TabGroup = '收进来' | '沉淀' | '发出去' | 'himind';
export const GROUPS: readonly TabGroup[] = ['收进来', '沉淀', '发出去', 'himind'];

export interface Tab {
  /** 名字：侧栏那一行、工具栏的标题、地址里都用它 */
  name: string;
  icon: IconName;
  /** 以前叫什么（并进来的旧页也算）：照旧名字找的到这一页 */
  was?: readonly string[];
  /** 一句话：这一页管什么（搜索也搜它） */
  summary: string;
  /** 搜索用的词，空格隔开 */
  keywords: string;
  group: TabGroup;
  /** 「高级」那一页：露出来了才有（advanced.ts） */
  advanced?: true;
}

export const TABS: readonly [Tab, ...Tab[]] = [
  {
    name: '收集',
    was: ['浏览器插件', '手机收集', 'iPhone', 'Telegram', 'GitHub 星标'],
    icon: 'inbox',
    summary: '连接 Chrome 插件、iPhone、Telegram 和 GitHub 星标，设置每个来源是否自动保存、下载图片和视频。',
    keywords: '浏览器插件 chrome 保存 连接 安装 X 推特 公众号 小红书 抖音 reddit youtube instagram 哔哩哔哩 b站 bilibili 网页 github 圆钮 自动保存 '
      + '手机收集 iphone 快捷指令 分享 二维码 扫码 icloud 云盘 收件箱 机器人 botfather 口令 '
      + '星标 star 点星 用户名 只读密钥 私密 同步记录 '
      + '下载媒体 图片 质量 清晰度 压缩 webp 高清 节省空间 失败 重试',
    group: '收进来',
  },
  {
    name: 'AI 功能',
    was: ['本地处理'],
    icon: 'spark',
    summary: '选择语义搜索、翻译、校对、自动归类和知识库使用的模型，设置收藏原因、视频转文字和本地处理的时间。',
    keywords: 'ai 语义搜索 按含义搜索 翻译 自动翻译 外文 转写 转文字 校对 整理 视频 语音识别 视频下载工具 youtube 自动归类 图片 画面 快速决策 拆解 沉淀 知识树 github 项目 中文介绍 重做封面 画图 封面提示词 整理提示词 思考深度 每日检查 自动检查 开关 '
      + '分配 收藏原因 为什么收 本地处理 队列 夜里 插电 慢速 内存 睡眠 风扇 立即开始',
    group: '沉淀',
  },
  {
    name: '知识库',
    icon: 'library',
    summary: '设置新存的收藏是否自动读进知识树、以前的收藏要不要补读，以及收藏按哪些方向拆解。',
    keywords: '知识库 自动读取 读进知识树 补读 以前的收藏 额度 花费 拆解 方向 说法 写作方法 选题 工具 词表 试跑 沉淀 长到知识树',
    group: '沉淀',
  },
  {
    name: 'GitHub',
    icon: 'github',
    summary: '管理 GitHub 项目的标签，确认 AI 提出的新标签和新分类，启用停用的分类，重新整理已有的项目。',
    keywords: 'github 项目 标签 分类 建议 待确认 合并 重命名 停用 启用 重新整理 重写介绍',
    group: '沉淀',
  },
  {
    name: '模型',
    was: ['AI 模型', '本地模型'],
    icon: 'chip',
    summary: '管理接口模型、图片生成模型、向量模型、本机 AI 工具和本地模型。密钥储存在本机钥匙串中。',
    keywords: 'ai 模型 大模型 接口 地址 密钥 key api openrouter openai chatgpt anthropic claude gemini deepseek 本机 测试 图片生成 画图 生图 '
      + '本地模型 语义搜索 向量 embedding 语音识别 下载 qwen 删除 释放空间',
    group: '沉淀',
  },
  {
    name: '资料库',
    icon: 'folder',
    summary: '查看资料库的位置和已用空间，设置导出的位置。',
    keywords: '位置 访达 空间 存储 文件夹 导出',
    group: '沉淀',
  },
  {
    name: '备份',
    icon: 'cloud',
    summary: '加密备份到外接硬盘、服务器或对象存储，仅备份新增和更改的内容。',
    keywords: '备份 还原 恢复 外接硬盘 移动硬盘 文件夹 密码 加密 restic 立即备份 恢复演练',
    group: '沉淀',
  },
  {
    name: '统计',
    icon: 'views',
    summary: '查看各时间段、各来源收藏了多少、收藏最多的作者、各类媒体的个数和占用空间、AI 处理了多少、知识库有多少内容，资料库各部分占多大、磁盘还剩多少，以及后台运行了多久、上次备份。',
    keywords: '统计 数量 多少 今天 本周 本月 今年 最近 30 天 来源 作者 未读 标星 归类 废纸篓 媒体 图片 动图 视频 头像 占用 空间 未下载 无法访问 '
      + 'AI 转写 校对 翻译 语义 索引 知识库 主题 条目 待归类 提问 费用 磁盘 剩余 正文 数据库 重新计算 '
      + '后台 运行时间 重启 插件 上次备份',
    group: '沉淀',
  },
  {
    name: '给其他 AI 用',
    icon: 'external',
    summary: '让这台 Mac 上的其他程序使用 himind 的本地模型。',
    keywords: '其他程序 共享 本机 接口 地址 端口 钥匙 key api',
    group: '发出去',
  },
  {
    name: '外观',
    icon: 'paintbrush',
    summary: '选择窗口背景的纸张和不透明度，设置是否显示菜单栏图标。',
    keywords: '外观 颜色 纸 纸色 米灰 白 透明 不透明度 背景 主题 玻璃 菜单栏 图标 隐藏',
    group: 'himind',
  },
  { name: SHORTCUTS, icon: 'keyboard', summary: '查看和更改快捷键。', keywords: '快捷键 键盘 按键 鼠标 触控板 多选 手势 自定义 shortcut keyboard', group: 'himind' },
  { name: '关于', icon: 'info', summary: 'himind 使用的开源软件及其许可证。', keywords: '关于 版本 开源 许可 license libwebp react restic', group: 'himind' },
  { name: ADVANCED, icon: 'sliders', summary: '仅供少数用户使用的功能，例如导入旧推文。', keywords: '高级 导入 旧推文 数据库 twitter.db higithub 说明书', group: 'himind', advanced: true },
];

/** 露出来的那几页 */
const shownTabs = () => TABS.filter((tab) => !tab.advanced || advancedShown());

/** 地址里写的那一页，旧名字到它现在在的那一页；不认识（或没写、藏着）的到露出来的第一页 */
export const tabByName = (name: string | undefined): Tab => {
  const shown = shownTabs();
  return shown.find((tab) => tab.name === name) ?? shown.find((tab) => name !== undefined && tab.was?.includes(name)) ?? shown[0]!;
};

/** 搜设置：名字、一句话、搜索用的词里有这几个字的（不分大小写）；没写字是全部 */
export function findTabs(query: string): Tab[] {
  const words = query.trim().toLowerCase();
  if (!words) return shownTabs();
  return shownTabs().filter((tab) => `${tab.name} ${tab.summary} ${tab.keywords}`.toLowerCase().includes(words));
}

/** 侧栏里按组列：只列有页的组，组的顺序照 GROUPS */
export function groupedTabs(): { group: TabGroup; tabs: Tab[] }[] {
  return GROUPS.map((group) => ({ group, tabs: shownTabs().filter((tab) => tab.group === group) })).filter((entry) => entry.tabs.length > 0);
}

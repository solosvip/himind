// 假外框里几个 GitHub 项目的中文介绍（GitHub这条线第 06 张起），全是编的：tidepool 样样都有；nightshift 每一样都写到最长、最多；
// lens-ocr 是早先写的那种，没有「怎么用上」和别的叫法。别的项目还没有介绍。
import type { ProjectIntro } from '../projectIntro';

/** 有介绍的那几个，GitHub 上的原简介 */
const DESCRIPTIONS: Record<string, string> = {
  tidepool: 'A local-first knowledge base you can ask questions to.',
  nightshift: 'Run several coding agents overnight and review their work in the morning.',
  'lens-ocr': 'Offline OCR that reads messy scans, tables and Chinese receipts.',
};

const INTROS: Record<string, Omit<ProjectIntro, 'line' | 'edited'>> = {
  tidepool: {
    about: '把散在各处的网页、PDF 和笔记拖进来，它在你自己的电脑上读完、建好索引。之后直接用大白话提问，回答后面都附着出处，点一下就回到原文那一段。',
    abilities: ['网页、PDF、Markdown 拖进来就能问', '每句回答都标出处，能跳回原文', '模型和资料都在本机，断网也能用'],
    scenes: ['写文章前，把攒下的资料问一遍', '合同和说明书太长，只想找其中一条', '资料不方便传到网上，又想用 AI 读'],
    usage: { forms: ['桌面软件', '命令行'], selfHost: true, needsKey: false },
    aliases: ['本地知识库', 'RAG 问答', '私人资料问答'],
    tags: ['知识库问答', '本地 AI'],
    tech: ['Python', 'SQLite', 'Ollama'],
  },
  nightshift: {
    about:
      '睡前把要做的事列成清单，它给每个编程助手分一件，各在各的文件夹里干，互不踩脚。早上打开看到的是一份份写好说明的改动，合不合你说了算。'
      + '哪件卡住了会自己换一个助手接着做，换过几回、为什么换都记在那件事的说明里，花了多少额度也一件件列着，看完就能接着派下一晚的活；'
      + '白天不用它时，清单、说明和改动都还留在自己的电脑上，随时翻得到。',
    abilities: [
      '几个编程助手同时开工，各改各的文件夹，互相看不见也不打架', '每件活单独一份改动，附一段写清改了什么、为什么改的说明',
      '卡住了自己换一个助手接着做，换过几回都记在那件事的说明里', '每个助手用掉多少额度分开记，到了定好的上限就停下来等天亮',
    ],
    scenes: [
      '手上攒了一长串小修小补，一件一件盯着做太费神，想在睡觉以前一次全派出去', '想拿同一件事比一比几个编程助手谁写得更好，又不想把每一个都从头装一遍',
      '白天一直在开会，想让代码自己往前走，晚上回来只看结果、只点头或者摇头', '项目里有几十处一样的老写法要换掉，机械又容易漏，找不到人愿意做这件事',
    ],
    usage: { forms: ['网页', '桌面软件', '手机 App', '命令行', '浏览器插件', '代码库', 'AI 技能包', '资料'], selfHost: true, needsKey: true },
    aliases: ['AI 编程调度', '多智能体编程', '夜间自动写代码', 'overnight coding agents', '编程助手排班表', '无人值守改代码'],
    tags: ['AI 编程', '智能体', '任务编排与自动化流程', '代码审查'],
    tech: ['Go', 'Git', 'Kubernetes Operator', 'PostgreSQL'],
  },
  'lens-ocr': {
    about: '拍歪的发票、发黄的扫描件、带合并格的中文表格，它都能认成能复制的字。全部在本机跑，一张图不到一秒，适合不想把文件传出去的场合。',
    abilities: ['拍歪、反光的照片也能认', '表格认完还是表格，能直接进 Excel', '一次认一整个文件夹'],
    scenes: ['报销时要把一叠发票录成表', '老书扫描件想变成能搜的文字'],
    usage: null,
    aliases: [],
    tags: ['文档处理', '图片处理'],
    tech: ['Python', 'ONNX'],
  },
};

/** 这个项目的介绍；一句话就是墙上那一句。还没有介绍的是 null */
export function fakeIntro(name: string, line: string): { intro: ProjectIntro; description: string } | null {
  const rest = INTROS[name];
  return rest ? { intro: { line, ...rest, edited: [] }, description: DESCRIPTIONS[name]! } : null;
}

/** 重写的那一份换上以后是什么样：用户自己改过的几样照现在的 */
export const keeping = (fresh: ProjectIntro, mine: ProjectIntro): ProjectIntro =>
  ({ ...fresh, ...Object.fromEntries(mine.edited.map((part) => [part, mine[part]])), edited: mine.edited });

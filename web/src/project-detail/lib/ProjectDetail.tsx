// 一个 GitHub 项目点开的样子（GitHub这条线第 04 张，照用户 2026-12-23 看过的小样）：封面（Cover，能换）→ 名字 →
// 作者、星数、语言、许可证 → 一句话 → 打开 GitHub、官网 → 话题 → 说明书全文。没有的那一样不出现，不留空位。
// 有中文介绍的（Intro，第 06 张起）：一句话写它的，下面接「是什么」；按钮下面是能做什么那几块，标签在里面，话题就不再写。
// 还没有介绍的（IntroNote，第 08 张）：一句话下面写 AI 写到哪了，没选模型、没写成的能点。
// 「编辑介绍」在原处摊开表单（IntroEditor，第 13 张）；AI 重新生成的先摆出新旧两份（IntroDraft），选了才换。
// 说明书上面是相近的几个项目（Related，第 10 张），点了换成它。
// 够宽时（放大铺满）左边有目录（toc 模块）。说明书是外文的，标题条右边有「翻译」：一句话和说明书一起换成中文（和网页正文同一套）。
// 上半截列表那一行里就有，点开马上画；话题、官网、许可证、说明书问后台（SavedArticle），全在本机，断网也看得到。
import { useEffect, useMemo, useState } from 'react';
import type { Item, ProjectCoverChoice, ProjectCoversApi, ProjectIntrosApi, Shell } from '../../bridge';
import type { ShownCategory } from '../../categories';
import { Icon } from '../../icons';
import { MarkdownBody, parseMarkdown, TITLE_ID } from '../../markdown';
import { holdBackup } from '../../media-files';
import { articleLinks, useSavedArticle } from '../../original-page';
import { Avatar, Button, SectionBar, Tag } from '../../parts';
import { Language, projectFacts } from '../../projects';
import { readingMinutes } from '../../reading';
import { countText } from '../../shared';
import { jumpToSection, TocLayout, type TocItem } from '../../toc';
import { useRootTranslation } from '../../tweet-detail';
import { Cover, type RedrawActs } from './Cover';
import { IntroAbout, IntroBlocks, IntroMine, IntroNote } from './Intro';
import { IntroDraft } from './IntroDraft';
import { IntroEditor } from './IntroEditor';
import { openForm, useIntroForm } from './introForm';
import { ownTitle, sameHead } from './readme';
import { Related, useRelated } from './Related';
import './projectDetail.css';

export interface ProjectDetailProps {
  item: Item;
  shell: Shell;
  /** 放在哪个分类（放了几个的照第一个）：星图的颜色、图标照它 */
  category: ShownCategory | undefined;
  /** 点了作者：去这个作者的页 */
  onAuthor?: () => void;
  /** 在浏览器里打开项目主页 */
  onOpen(): void;
  /** 给这个项目写中文介绍，排上了回 true */
  onIntro?: () => Promise<boolean>;
  /** 自己改介绍、换不换重写的那一份 */
  intros: ProjectIntrosApi;
  /** 点了一个标签：回首页找同一个标签的 */
  onTag(tag: string): void;
  /** 换封面用的几条；没给的不出「更换封面」 */
  covers?: ProjectCoversApi;
  /** 照这个项目重新画一张封面；没给的不出「重做封面」 */
  redraws?: RedrawActs;
  /** 去设置给翻译、写介绍选模型 */
  onPickModel?: () => void;
  /** 一个项目放在哪个分类（相近的那几个的星图照它） */
  categoryOf(item: Item): ShownCategory | undefined;
  /** 点了相近的一个 */
  onRelated(item: Item): void;
}

const NO_COVERS: ProjectCoverChoice[] = [];

/** 等翻译那一份、相近的几个最多这么久，过了先画原文 */
const LATE_MS = 200;

export function ProjectDetail({
  item, shell, category, onAuthor, onOpen, onIntro, intros, onTag, covers, redraws, onPickModel, categoryOf, onRelated,
}: ProjectDetailProps) {
  const facts = projectFacts(item);
  const answer = useSavedArticle(shell, item);
  const saved = answer?.ok ? answer.value : null;
  const project = saved?.project ?? null;
  const translation = useRootTranslation(shell, item, onPickModel, true);
  const related = useRelated(shell, item);
  const chinese = translation.translated?.article ?? null;
  // 说明书里只在备份里的图：「从备份恢复」照这份定（和网页一样交给 media-files）
  const backup = saved?.backup ?? null;
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const [late, setLate] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setLate(true), LATE_MS);
    return () => clearTimeout(timer);
  }, []);
  const written = saved?.text ?? null;
  const translated = chinese ? chinese.blocks.flatMap((block) => ('text' in block ? [block.text] : [])).join('\n\n') : null;
  // 翻过的那一份到之前先空着（平常一眨眼），免得说明书先闪一下外文；相近的几个也等一下，免得说明书画好又被它往下推
  const text = written === null || ((translation.loading || related === null) && !late) ? null : (translated ?? written);
  const doc = useMemo(() => (text === null ? null : parseMarkdown(text)), [text]);
  const links = useMemo(() => {
    const plain = articleLinks(shell);
    // 译文里小标题换成了中文，指过去的还是原来的名字：照原文里第几个标题找
    const section = (id: string | null, name: string) => {
      const to = id ?? (doc && written !== null ? sameHead(parseMarkdown(written), doc, name) : null);
      if (to) jumpToSection(to);
    };
    return { ...plain, section };
  }, [shell, doc, written]);
  const items: TocItem[] = useMemo(() => (doc ? [{ t: facts.name, id: TITLE_ID, lv: 1 }, ...doc.toc] : []), [doc, facts.name]);
  const intro = project?.intro ?? null;
  // 自己改到一半的（放在页面外面，点开别的项目再回来还在）
  const { form, wanted } = useIntroForm(item.id);
  useEffect(() => {
    if (wanted && project) openForm(item.id, project.intro);
  }, [wanted, project, item.id]);
  const line = intro?.line || (chinese ? chinese.title : (translation.original?.article?.title ?? facts.line));
  const tagged = !!intro && intro.tags.length + intro.tech.length > 0;
  const heading = doc && ownTitle(doc.title, facts.name);
  return (
    <TocLayout items={items}>
      <div className="detail-col toc-main">
        <article className="project-detail">
          <div className="project-detail-cover" id={`sec-${TITLE_ID}`}>
            <Cover
              key={item.id}
              {...{ item, category, redraws }}
              project={facts}
              covers={project?.covers ?? NO_COVERS}
              redraw={project?.redraw ?? null}
              api={covers}
            />
          </div>
          <h1 className="project-detail-name" data-author-head="" data-content="">
            {facts.name}
          </h1>
          <div className="project-detail-facts">
            <span className="project-detail-owner">
              <Avatar src={item.avatar} name={facts.owner} seed={facts.owner} size="xs" data-content="" />
              <button type="button" className="part-focus" disabled={!onAuthor} onClick={onAuthor} data-content="">
                {facts.owner}
              </button>
            </span>
            {facts.stars !== null && (
              <span className="project-detail-stars">
                <Icon name="star" size="sm" />
                {countText(facts.stars)}
              </span>
            )}
            {facts.language && <Language name={facts.language} />}
            {project?.license && <span>{project.license}</span>}
          </div>
          {form && <IntroEditor id={item.id} {...{ form, intro }} hint={facts.line} intros={intros} labels={shell.projectTags} />}
          {!form && intro && project?.draft && <IntroDraft id={item.id} intro={intro} draft={project.draft} intros={intros} />}
          {!form && line && (
            <p className="project-detail-line" data-content="">
              {line}
            </p>
          )}
          {!form && intro && <IntroAbout intro={intro} />}
          {!form && project?.introState && (
            <IntroNote state={project.introState} again={!!intro} onWrite={onIntro} onPickModel={onPickModel} />
          )}
          {project?.archived && (
            <p className="project-detail-archived">
              <Icon name="archive" size="sm" />
              已归档，作者不再维护
            </p>
          )}
          {!form && (
            <div className="project-detail-acts">
              <Button variant="primary" icon="external" onClick={onOpen}>
                打开 GitHub
              </Button>
              {project?.website && (
                <Button data-tip={project.website} onClick={() => shell.openLink(project.website!)}>
                  官网
                </Button>
              )}
              {project && (
                <Button variant="plain" icon="pencil" onClick={() => openForm(item.id, intro)}>
                  编辑介绍
                </Button>
              )}
              {/* 没有说明书、只有一句话要翻的，「翻译」没有标题条可放；一句话已经是中文介绍的不用翻 */}
              {saved && written === null && !intro?.line && translation.line}
            </div>
          )}
          {!form && intro && <IntroBlocks {...{ intro, onTag }} />}
          {!form && intro && <IntroMine intro={intro} />}
          {project && !form && !tagged && project.topics.length > 0 && (
            <div className="project-detail-topics" aria-label="话题">
              {project.topics.map((topic) => (
                <Tag key={topic} onClick={() => onTag(topic)}>
                  {topic}
                </Tag>
              ))}
            </div>
          )}
          {answer && related && related.length > 0 && <Related items={related} categoryOf={categoryOf} onOpen={onRelated} />}
          {answer && !answer.ok && <p className="project-detail-failed">无法读取说明书：{answer.message}</p>}
          {/* 从 HiGitHub 搬来的，说明书还在一个个去取；点开的这一个后台先取，取到了自己换上 */}
          {project?.readme && (
            <p className="project-detail-failed" role="status">
              {project.readme.problem ? `说明书无法下载：${project.readme.problem}` : '正在下载说明书，完成后显示在此处'}
            </p>
          )}
          {doc && text && (
            <section className="project-readme" aria-label="说明书">
              <SectionBar>
                <h2>说明书</h2>
                <span className="section-bar-note">约 {readingMinutes(text)} 分钟读完</span>
                {translation.line}
              </SectionBar>
              {heading && <div className="project-readme-title">{heading}</div>}
              <MarkdownBody doc={doc} links={links} />
            </section>
          )}
        </article>
      </div>
    </TocLayout>
  );
}

// 项目的中文介绍（GitHub这条线第 06 张起；几块叫什么、先后照用户 2026-12-23 看过的小样，和 HiGitHub 的预览一样）：
// 名字那一行下面先是一句话和「是什么」（IntroAbout）；按钮下面两两并排：能做什么 | 什么时候用得上，怎么用上 | 别人会怎么叫它和标签（IntroBlocks）。
// 这一栏窄了排成一列。没有的那一块不出现；只有标签没有叫法的，那一块写「标签」。
import type { ReactNode } from 'react';
import type { ProjectIntro } from '../../bridge';
import { Tag } from '../../parts';
import './intro.css';

/** 「是什么」那一段 */
export const IntroAbout = ({ intro }: { intro: ProjectIntro }) =>
  intro.about ? (
    <p className="project-intro-about" data-content="">
      {intro.about}
    </p>
  ) : null;

export function IntroBlocks({ intro }: { intro: ProjectIntro }) {
  const { abilities, scenes, usage, aliases } = intro;
  const tags = [...new Set([...intro.tags, ...intro.tech])];
  if (!abilities.length && !scenes.length && !usage && !aliases.length && !tags.length) return null;
  return (
    <div className="project-intro">
      {abilities.length > 0 && (
        <Block title="能做什么">
          <Points lines={abilities} />
        </Block>
      )}
      {scenes.length > 0 && (
        <Block title="什么时候用得上">
          <Points lines={scenes} />
        </Block>
      )}
      {usage && (
        <Block title="怎么用上">
          <dl className="project-intro-usage">
            {usage.forms.length > 0 && <Fact name="形式">{usage.forms.join('、')}</Fact>}
            <Fact name="部署">{usage.selfHost ? '需要自行部署' : '不需要'}</Fact>
            <Fact name="密钥">{usage.needsKey ? '需要填写' : '不需要'}</Fact>
          </dl>
        </Block>
      )}
      {(aliases.length > 0 || tags.length > 0) && (
        <Block title={aliases.length ? '别人会怎么叫它' : '标签'}>
          {aliases.length > 0 && <p data-content="">{aliases.join('、')}</p>}
          {tags.length > 0 && (
            <div className="project-intro-tags" aria-label="标签">
              {tags.map((tag) => (
                <Tag key={tag}>{tag}</Tag>
              ))}
            </div>
          )}
        </Block>
      )}
    </div>
  );
}

const Block = ({ title, children }: { title: string; children: ReactNode }) => (
  <section>
    <h2>{title}</h2>
    {children}
  </section>
);

const Points = ({ lines }: { lines: readonly string[] }) => (
  <ul data-content="">
    {lines.map((line) => (
      <li key={line}>{line}</li>
    ))}
  </ul>
);

const Fact = ({ name, children }: { name: string; children: ReactNode }) => (
  <>
    <dt>{name}</dt>
    <dd data-content="">{children}</dd>
  </>
);

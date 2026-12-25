// 项目的中文介绍（GitHub这条线第 06 张起；几块叫什么、先后照用户 2026-12-23 看过的小样，和 HiGitHub 的预览一样）：
// 名字那一行下面先是一句话和「是什么」（IntroAbout）；按钮下面两两并排：能做什么 | 什么时候用得上，怎么用上 | 别人会怎么叫它和标签（IntroBlocks）。
// 这一栏窄了排成一列。没有的那一块不出现；只有标签没有叫法的，那一块写「标签」。
// 标签点了回首页找同一个标签的；自己改过的几样，最下面一句写着（第 13 张）。
// 还没有介绍的（第 08 张，AI 写），「是什么」那里换成一句写到哪了（IntroNote）：没选模型的去选，没写的、没写成的能点。
import { useState, type ReactNode } from 'react';
import type { IntroState, ProjectIntro } from '../../bridge';
import { Button, StatusDot, Tag } from '../../parts';
import { PART_NAMES } from './introForm';
import './intro.css';

/** 「是什么」那一段 */
export const IntroAbout = ({ intro }: { intro: ProjectIntro }) =>
  intro.about ? (
    <p className="project-intro-about" data-content="">
      {intro.about}
    </p>
  ) : null;

const NOTES: Record<IntroState['phase'], { text: string; act: string | null }> = {
  unset: { text: '选择模型后，可生成中文介绍', act: '选择模型' },
  idle: { text: '尚无中文介绍', act: '生成' },
  waiting: { text: '正在生成中文介绍，完成后显示在此处', act: null },
  failed: { text: '未能生成中文介绍', act: '重试' },
};

/** 介绍写到哪了。again：已经有一份、正在重新写；onWrite 排上了回 true */
export function IntroNote({ state, again, onWrite, onPickModel }: {
  state: IntroState;
  again: boolean;
  onWrite?: () => Promise<boolean>;
  onPickModel?: () => void;
}) {
  const [busy, setBusy] = useState(false);
  const { text, act } = NOTES[state.phase];
  const run = state.phase === 'unset' ? onPickModel : onWrite;
  const click = async () => {
    setBusy(true);
    await run?.();
    setBusy(false);
  };
  const said = again && state.phase === 'waiting' ? '正在重新生成中文介绍，完成后可对照新旧两份' : state.problem ? `${text}：${state.problem}` : text;
  return (
    <div className="project-intro-note" data-phase={state.phase} role="status">
      {state.phase === 'waiting' && <StatusDot state="running" />}
      <span>{said}</span>
      {act && run && (
        <Button size="sm" busy={busy} onClick={() => void click()}>
          {act}
        </Button>
      )}
    </div>
  );
}

export function IntroBlocks({ intro, onTag }: { intro: ProjectIntro; onTag(tag: string): void }) {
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
                <Tag key={tag} onClick={() => onTag(tag)}>
                  {tag}
                </Tag>
              ))}
            </div>
          )}
        </Block>
      )}
    </div>
  );
}

/** 自己改过哪几样 */
export const IntroMine = ({ intro }: { intro: ProjectIntro }) =>
  intro.edited.length > 0 ? (
    <p className="project-intro-mine">已自行修改，重新生成时保留：{intro.edited.map((part) => PART_NAMES[part]).join('、')}</p>
  ) : null;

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

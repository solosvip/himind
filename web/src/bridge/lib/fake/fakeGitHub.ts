// 假外框里 GitHub 那几条：跟着星标（fakeStars）、从 HiGitHub 导入（fakeHiGitHub）、AI 写中文介绍（fakeIntroWriting）、换封面（fakeProjectCovers）、
// 首页要的介绍和话题（fakeProjectHome）、标签表（fakeProjectTags）、重新整理（fakeRework）、相近的几个（fakeProjects）。
import { fakeProjectCovers } from './fakeProjectCovers';
import { fakeProjectHome } from './fakeProjectHome';
import { fakeProjectTags } from './fakeProjectTags';
import { fakeRework } from './fakeRework';

export { fakeHiGitHub } from './fakeHiGitHub';
export { fakeIntroWriting } from './fakeIntroWriting';
export { answerRelated } from './fakeProjects';
export { fakeStars } from './fakeStars';

type Around = Parameters<typeof fakeProjectCovers>[0];
type Undos = Parameters<typeof fakeProjectTags>[2];

/** 首页、标签表、封面、重新整理看的是同一批项目，一起造；shown 是给检查摆布的那几样 */
export function fakeProjectPages(around: Around, deliver: (message: unknown) => void, undos: Undos) {
  const covers = fakeProjectCovers(around, deliver), tags = fakeProjectTags(around, deliver, undos);
  const home = fakeProjectHome(() => around().items, tags.introOf, deliver);
  const rework = fakeRework(around, tags.introOf, deliver);
  return {
    covers, tags, home, rework,
    shown: { covers: covers.controls, projectHome: home.controls, projectTags: tags.controls, rework: rework.controls },
  };
}

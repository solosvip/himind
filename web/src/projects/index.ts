// GitHub 项目（GitHub这条线第 03 张）：列表和点开的那一栏共用的几样，对外只有这一个入口。
// 封面（存下来的封面，没有的画星图：同一个项目每次一样，颜色照分类）、那句话怎么折行、语言和它的小圆点、从列表的一条里取出这些（projectFacts）；
// GitHub 星标走到哪一步怎么说（stars），收着星标时一颗颗亮起来的那片星（StarSky）。
export { Language } from './lib/Language';
export { projectColor } from './lib/projectColor';
export { ProjectCover, type ProjectCoverProps } from './lib/ProjectCover';
export { lineCount, ProjectLine } from './lib/ProjectLine';
export { projectFacts, type ProjectFacts } from './lib/projectFacts';
export { needsYou, restOf, starsLine, troubleText } from './lib/stars';
export { StarSky } from './lib/StarSky';
import './lib/projects.css';

// 待归类的一项像树上哪一处，页上怎么写。
import type { Nearby } from '../../bridge';
import { pathText } from '../../knowledge';

/** 待归类的一项像树上哪一处：有像的主题认头一个；没有的认头一处主干、分支，只说明大概在哪一带 */
export const nearest = (near: readonly Nearby[]) => near.find((one) => one.kind === 'topic') ?? near[0];
/** 新主题先放在哪几层下面：像的是主题就和它同一支，是主干、分支就是它自己那一支 */
export const branchNear = (near: Nearby | undefined) => (!near ? [] : near.kind === 'topic' ? near.path : [...near.path, near.name]);
/** 页上怎么写：主题只写名字，主干、分支连上面几层一起写 */
export const nearName = (near: Nearby) => (near.kind === 'topic' ? near.name : pathText(branchNear(near)));

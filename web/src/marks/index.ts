// 要标黄的字在页上哪里：搜的词处处都标，知识库点过来的一句原话只标它自己那一处。
// 窗口里的详情（search 的 useDetailHits）和原版框里那一段（original-page 的 frameMarks）用的是同一份，两边标出来的一样。
// 不引用样式和 React：框里那一段单独打包，会把这里整个带进去。
export { findMarks, type Marking } from './lib/findMarks';

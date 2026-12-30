// 自动读取时一次存入太多，后台先停住（知识库第 39 张）：说一声多了几条，点「开始读取」「不读取」就地定下来。没点的，设置「知识库」里一直留着那一行。
// 打开窗口时问一回，往后听后台说读收藏那边动了再问；同一批只说一回，又多出来几条不重复说。
import { STUDY_SIGN, type WindowShell } from '../../bridge';

/** say：有这么多条在等。回来的一叫就不听了 */
export function createHeld(shell: Pick<WindowShell, 'subscribe' | 'study'>, say: (count: number) => void): () => void {
  let on = true, told = false;
  const look = () =>
    void shell.study.state().then((result) => {
      if (!on || !result.ok) return;
      const { held } = result.value;
      if (held && !told) say(held);
      told = held > 0;
    });
  const off = shell.subscribe((event) => {
    if (event.type === 'kb' && event.ids?.includes(STUDY_SIGN)) look();
  });
  look();
  return () => {
    on = false;
    off();
  };
}

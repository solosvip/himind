// 假外框的看大图「存原尺寸图片」（第 1 段第 20 张工单）：不真的写文件，只记下存了什么名字（重名照外框加「 2」），
// 「在访达中显示」只认存过的；检查看 F().saves 里存过、打开过什么，failSave 演存不成。
// 只记了原地址的图（src 是 http 开头的，待定第 42 张）：外框叫后台先从原网站下，这里照 gone 里写的演「原图已不可访问」，fromSite 记着叫后台下过哪几张。
// 导出到哪（下载与导出「导出放哪」）：带 folder 的存进那里，只认导出放哪给过的（placed），不写是「下载」。
export const FAKE_DOWNLOADS = '/Users/me/Downloads';

export interface FakeSaves {
  /** 存过的，先存的在前（完整路径） */
  saved: string[];
  /** 在访达里显示过的 */
  revealed: string[];
  /** 下一回存图片回这个原因（null 是照常存） */
  failure: string | null;
  /** 原网站已经拿不到的地址：存它时后台回「原图已不可访问」 */
  gone: string[];
  /** 叫后台从原网站下过的地址 */
  fromSite: string[];
}

type Reply = { status: number; body: unknown };

export function fakeSaves(placed: (folder: string) => boolean) {
  const state: FakeSaves = { saved: [], revealed: [], failure: null, gone: [], fromSite: [] };
  return {
    state,
    save({ src, format, name, folder = FAKE_DOWNLOADS }: { src: string; format: string; name: string; folder?: string }): Reply {
      if (folder !== FAKE_DOWNLOADS && !placed(folder)) return { status: 400, body: { error: '无法导出到此文件夹，请重新选择' } };
      if (state.failure) return { status: 500, body: { error: state.failure } };
      if (/^https?:/.test(src)) {
        state.fromSite.push(src);
        if (state.gone.includes(src)) return { status: 410, body: { error: '原图已不可访问' } };
      }
      let n = 1;
      const ending = format === 'original' ? 'jpg' : format;
      const file = () => `${folder}/${n === 1 ? name : `${name} ${n}`}.${ending}`;
      while (state.saved.includes(file())) n += 1;
      state.saved.push(file());
      return { status: 200, body: { path: file() } };
    },
    reveal(path: string): Reply {
      if (!state.saved.includes(path)) return { status: 404, body: { error: '此文件不存在，可能已被移动或删除' } };
      state.revealed.push(path);
      return { status: 200, body: { path } };
    },
  };
}

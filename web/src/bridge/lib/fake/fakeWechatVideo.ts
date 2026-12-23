// 假外框照后台的样子回公众号原版里的视频（app/Sources/Agent/Window/WechatVideos.swift，公众号这条线第 20 张）：
// 问取不取得到——failure 写了回它当原因（后台取不到：删了、原文改了、连不上微信），不写回这段视频的样子；wait 毫秒以后才回。
// 播放器的地址：正式版是外框认的 himind://files/wxvideo/…，检查里浏览器放不了，换成检查当场录的那一小段（src；不给就照正式版写，放不出来）。
// asked 记着问过哪几段（收藏编号、视频编号）。file 写了就说放的这段在资料库「视频」里叫这个名字（第 23 张），下没下照假的单独下载那边记着的说
// （stateOf；没动过的算没下），那边也就认得这个文件。
import { WECHAT_VIDEO_PATH, wechatVideoAddress } from '../wechatVideoProtocol';
import type { FakeReply } from './fakePages';

export interface FakeWechatVideoControls {
  /** 回话前等多久（毫秒） */
  wait: number;
  /** 写了就是取不到、写它当原因 */
  failure: string | null;
  /** 播放器读的地址（检查当场录的一小段） */
  src: string | null;
  /** 写了就说放的这段在资料库「视频」里叫这个名字；不写是后台还没记它 */
  file: string | null;
  asked: { id: number; video: string }[];
}

/** stateOf：这条收藏里这个视频下没下（假的单独下载那边记着的，没动过的算没下） */
export function fakeWechatVideo(stateOf: (id: number, file: string) => string) {
  const controls: FakeWechatVideoControls = { wait: 0, failure: null, src: null, file: null, asked: [] };
  const told = (id: number) => (controls.file === null ? {} : { file: controls.file, state: stateOf(id, controls.file) });
  return {
    controls,
    address: (id: number, video: string) => controls.src ?? wechatVideoAddress(id, video),
    answer(method: string, path: string, body: string | undefined): Promise<FakeReply> | null {
      if (path !== WECHAT_VIDEO_PATH) return null;
      let asked: { id?: unknown; video?: unknown } = {};
      try {
        asked = JSON.parse(body ?? '') as typeof asked;
      } catch {
        // 下面当读不懂
      }
      if (method !== 'POST' || !Number.isInteger(asked.id) || typeof asked.video !== 'string') {
        return Promise.resolve({ status: 400, body: { error: '正文要写成 {"id": 收藏编号, "video": "wxv_…"}' } });
      }
      const { id, video } = asked as { id: number; video: string };
      controls.asked.push({ id, video });
      const reply: FakeReply = controls.failure
        ? { status: 404, body: { error: controls.failure } }
        : { status: 200, body: { src: wechatVideoAddress(id, video), width: 1280, height: 720, duration: 120, ...told(id) } };
      return new Promise((resolve) => setTimeout(() => resolve(reply), controls.wait));
    },
  };
}

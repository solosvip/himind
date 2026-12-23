// 公众号原版里点了一段视频，后台回的样子（公众号这条线第 20、23 张）：后台照样例写的网页读得懂（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseWechatVideo } from './wechatVideoProtocol';

describe('公众号原版里的视频', () => {
  test('后台回的读得懂：播放器的地址、尺寸，这段视频在资料库里叫什么、下没下（播放器上的下载、删除照它）', () => {
    expect(parseWechatVideo(samples.wechatVideo)).toEqual({
      src: 'himind://files/wxvideo/7/wxv_4800000000000000001',
      width: 1280,
      height: 720,
      duration: 120,
      file: { name: '3.mp4', state: 'remote' },
    });
  });

  test('后台还没记这段（没写文件名）、下没下写的认不出：照样放，只是不知道是资料库里哪个文件（播放器上没有下载那几项）', () => {
    const { file: _file, state: _state, ...bare } = samples.wechatVideo;
    expect(parseWechatVideo(bare)?.file).toBeNull();
    expect(parseWechatVideo({ ...samples.wechatVideo, state: 'downloading' })?.file).toBeNull();
    expect(parseWechatVideo({ ...samples.wechatVideo, file: '' })?.file).toBeNull();
  });

  test('地址不是外框认的那种、尺寸不对：整个不认（防：拿去放一个打不开的地址）', () => {
    expect(parseWechatVideo({ ...samples.wechatVideo, src: 'https://mpvideo.qpic.cn/x.mp4' })).toBeNull();
    expect(parseWechatVideo({ ...samples.wechatVideo, width: -1 })).toBeNull();
    expect(parseWechatVideo({ ...samples.wechatVideo, duration: 'long' })).toBeNull();
  });
});

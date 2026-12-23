"""用真实 Developer ID 签过的检查版实测安装，不登记登录项、不打开窗口、不用正式资料库或端口。"""
import json
import plistlib
import socket
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

from 安装应用 import 安装
from 安装进程 import 状态, 进程们, 退出
from 应用签名 import 检查编号, 清单, 签名, 验证


def 检查(来源: Path):
    验证(来源, 检查编号)
    with tempfile.TemporaryDirectory(prefix='himind-install-check-') as 临时:
        根 = Path(临时).resolve()
        应用 = 根 / '安装位置/himind 检查版.app'
        资料库 = 根 / '资料库'
        with socket.socket() as 插座:
            插座.bind(('127.0.0.1', 0))
            端口 = 插座.getsockname()[1]
        assert 端口 != 17861
        try:
            安装(来源, 应用, 资料库, 端口)
            assert 状态(端口)['build'] == 清单(来源)['HimindBuild']
            assert not (应用 / 'Contents/Library/LaunchAgents').exists()
            # 这个命令只允许正式版；检查版即使有有效 Developer ID 签名，也不能触碰登录项。
            管理 = subprocess.run([str(应用 / 'Contents/MacOS/Shell'), '--agent-service', 'start'], capture_output=True, timeout=5)
            assert 管理.returncode == 2 and '检查版'.encode() in 管理.stderr
            print('✓ 签名与身份核对通过；检查版起来，拒绝管理登录项', flush=True)

            推文 = {
                '__typename': 'Tweet', 'rest_id': '100',
                'core': {'user_results': {'result': {'__typename': 'User', 'rest_id': 'u-test', 'core': {'screen_name': 'test'}}}},
                'legacy': {'id_str': '100', 'user_id_str': 'u-test', 'conversation_id_str': '100',
                           'full_text': '安装检查的虚构收藏', 'created_at': 'Thu Oct 22 08:00:00 +0000 2026'},
            }
            数据 = {'version': 1, 'source': 'x', 'action': 'save', 'page_url': 'https://x.com/home',
                  'root': {'kind': 'tweet', 'id': '100', 'url': 'https://x.com/i/status/100'},
                  'conversation_id': '100', 'tweets': [推文], 'captured_at': '2026-11-10T01:00:00Z'}
            请求 = urllib.request.Request(f'http://127.0.0.1:{端口}/v1/collect', json.dumps(数据).encode(),
                                       headers={'Content-Type': 'application/json', 'Origin': 'chrome-extension://himind-test'})
            with urllib.request.urlopen(请求, timeout=5) as 回话:
                assert 回话.status == 200
            assert 状态(端口)['today'] == 1

            新版 = 根 / '新版.app'
            subprocess.run(['/usr/bin/ditto', str(来源), str(新版)], check=True)
            文件 = 新版 / 'Contents/Info.plist'
            清单内容 = 清单(新版)
            清单内容['HimindBuild'] = 'signed-install-new'
            文件.write_bytes(plistlib.dumps(清单内容))
            签名(新版)
            旧进程 = 进程们(应用)
            for _ in range(5):
                安装(新版, 应用, 资料库, 端口)
            assert 状态(端口)['build'] == 'signed-install-new'
            assert not set(旧进程) & set(进程们(应用))
            assert 状态(端口)['today'] == 1
            assert len(list((资料库 / '数据库/升级前备份').glob('*.sqlite'))) == 3
            with urllib.request.urlopen(f'http://127.0.0.1:{端口}/v1/items', timeout=5) as 回话:
                assert json.load(回话)['items'][0]['lead'] == '安装检查的虚构收藏'
            print('✓ 连续升级后旧后台退出，新版状态匹配，收藏仍在，快照只留三份', flush=True)

            # 改坏资源后必须在停旧程序之前被签名核对挡住。
            (新版 / 'Contents/Resources/web/index.html').write_text('篡改检查')
            活着的 = 进程们(应用)
            try:
                安装(新版, 应用, 资料库, 端口)
            except subprocess.CalledProcessError:
                pass
            else:
                raise AssertionError('资源已被修改，安装却没有拒绝')
            assert 进程们(应用) == 活着的 and 状态(端口)['build'] == 'signed-install-new'
            print('✓ 签名被破坏时不退出旧后台、不替换应用', flush=True)
        finally:
            if 应用.exists():
                退出(应用)


if __name__ == '__main__':
    检查(Path(sys.argv[1]).resolve())

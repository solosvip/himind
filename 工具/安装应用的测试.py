"""安装入口的边界：检查版不能触及正式应用、资料库、端口或登录项。"""
import tempfile
import io
import os
import unittest
import plistlib
import select
import shutil
import sqlite3
import subprocess
from pathlib import Path
from unittest.mock import patch
from contextlib import closing, redirect_stdout

from 安装应用 import 安装, 检查位置, 位置记录, 记着的资料库, 要先问放哪
from 安装进程 import 停用, 启动, 打开窗口


class 安装边界测试(unittest.TestCase):
    def test_检查版只能装在临时位置并带临时资料库和独立端口(self):
        with tempfile.TemporaryDirectory() as 临时:
            根 = Path(临时)
            检查位置(根 / 'himind 检查版.app', 根 / '资料库', 18091)
            for 应用, 资料库, 端口 in [
                (Path('/Applications/himind.app'), 根 / '资料库', 18091),
                (根 / 'himind 检查版.app', Path.home() / 'Documents/himind资料库', 18091),
                (根 / 'himind 检查版.app', 根 / '资料库', 17861),
                (根 / 'himind 检查版.app', 根 / '资料库', 0),
                (根 / 'himind 检查版.app', 根 / 'himind 检查版.app/资料库', 18091),
            ]:
                with self.subTest(应用=应用, 资料库=资料库, 端口=端口), self.assertRaises(ValueError):
                    检查位置(应用, 资料库, 端口)


class 安装事务测试(unittest.TestCase):
    def setUp(self):
        self.临时 = tempfile.TemporaryDirectory()
        self.addCleanup(self.临时.cleanup)
        self.根 = Path(self.临时.name)
        # 平台自带的 /bin/sleep 带有系统路径限制，不能搬进临时应用运行；用现有编译器编一个无副作用的小进程。
        # 它一跑起来先往外写一个字，「运行」等到这个字才往下走。
        self.样本 = self.根 / '进程样本'
        编译器 = ['xcrun', 'clang'] if shutil.which('xcrun') else ['cc']  # GitHub 的 Linux 上没有 xcrun
        subprocess.run([*编译器, '-x', 'c', '-o', str(self.样本), '-'],
                       input='#include <unistd.h>\nint main(void) { write(1, "r", 1); for (;;) pause(); }\n', text=True, check=True)
        self.来源 = self.建应用('待安装.app', 'new')
        self.目标 = self.建应用('已安装.app', 'old')
        self.旁人 = self.建应用('别人的检查.app', 'unrelated')
        self.资料库 = self.根 / '资料库'
        (self.资料库 / '数据库').mkdir(parents=True)
        with closing(sqlite3.connect(self.资料库 / '数据库/核心库.sqlite')) as 库, 库:
            库.execute('CREATE TABLE items (name TEXT)')
            库.execute("INSERT INTO items VALUES ('原有收藏')")
        # 系统签名是外部边界；本机的签名实测另用真实 Developer ID，CI 不装私钥。
        签名 = patch('安装应用.验证')
        self.签名 = 签名.start()
        self.addCleanup(签名.stop)

    def 建应用(self, 名字, 版本):
        应用 = self.根 / 名字
        (应用 / 'Contents/MacOS').mkdir(parents=True)
        for 程序 in ('Shell', 'Agent'):
            shutil.copy(self.样本, 应用 / 'Contents/MacOS' / 程序)
        with (应用 / 'Contents/Info.plist').open('wb') as 文件:
            plistlib.dump({'HimindBuild': 版本}, 文件)
        return 应用

    def 运行(self, 应用, 程序='Agent'):
        # 等假程序真跑起来（写出那一个字）才往下走（待定第 85 张，2026-12-03）。刚复制出来的程序头一回启动，macOS 的安全检查
        # （AppleSystemPolicy）先把它扣在启动途中评估：这时 Popen 已经返回，按程序路径却还找不到它，安装脚本发不了 TERM；
        # 程序文件接着被删掉的话，评估不通过、被系统直接杀掉（-9）。CI 虚拟机里约一成撞上，本机终端不做这个评估、撞不上。
        # 真安装不受影响：启动新版要等新后台回话，那时评估早就过了。
        进程 = subprocess.Popen([str(应用 / 'Contents/MacOS' / 程序), '60'], stdout=subprocess.PIPE)
        def 清理():
            if 进程.poll() is None:
                进程.terminate()
            进程.wait(timeout=3)
            进程.stdout.close()
        self.addCleanup(清理)
        就绪, _, _ = select.select([进程.stdout], [], [], 10)
        self.assertTrue(就绪 and os.read(进程.stdout.fileno(), 1) == b'r', f'{应用.name} 里的 {程序} 10 秒内没跑起来')
        return 进程

    def 版本(self):
        with (self.目标 / 'Contents/Info.plist').open('rb') as 文件:
            return plistlib.load(文件)['HimindBuild']

    def test_换新版前退出两个旧程序不碰旁人且先有数据库快照(self):
        外框 = self.运行(self.目标, 'Shell')
        后台 = self.运行(self.目标)
        旁人 = self.运行(self.旁人)
        def 启动新版(*_):
            self.assertEqual(self.版本(), 'new')
            快照 = list((self.资料库 / '数据库/升级前备份').glob('*.sqlite'))
            self.assertEqual(len(快照), 1)
            with closing(sqlite3.connect(快照[0])) as 库:
                self.assertEqual(库.execute('SELECT name FROM items').fetchall(), [('原有收藏',)])
            return True
        with patch('安装应用.启动', side_effect=启动新版):
            self.assertTrue(安装(self.来源, self.目标, self.资料库, 18091))
        self.assertEqual(外框.wait(timeout=3), -15)
        self.assertEqual(后台.wait(timeout=3), -15)
        self.assertIsNone(旁人.poll())
        self.assertEqual(list(self.根.glob('.himind-install-*')), [])
        # 装着的旧版只核对它带着的程序（旧版可能还没有 restic）；要装的新版要齐全
        self.签名.assert_any_call(self.目标.resolve(), 'com.suxingxing.himind.check', 齐全=False)
        self.签名.assert_any_call(self.来源.resolve(), 'com.suxingxing.himind.check')

    def test_新后台启动失败恢复旧应用再报错(self):
        self.运行(self.目标)
        新进程 = []
        def 启动时(*_):
            if self.版本() == 'new':
                新进程.append(self.运行(self.目标))
                raise RuntimeError('模拟新版启动失败')
            return True
        with patch('安装应用.启动', side_effect=启动时), self.assertRaisesRegex(RuntimeError, '模拟新版启动失败'):
            安装(self.来源, self.目标, self.资料库, 18091)
        self.assertEqual(self.版本(), 'old')
        self.assertEqual(新进程[0].wait(timeout=3), -15)
        self.assertEqual(list(self.根.glob('.himind-install-*')), [])

    def test_停旧服务后报错也恢复一次旧版后台并清理暂存(self):
        状态 = {'后台': 'old'}
        调用 = []
        def 停到一半(*_):
            状态['后台'] = None
            调用.append('旧服务已停')
            raise RuntimeError('模拟停用命令超时')
        def 恢复旧版(*_):
            调用.append('恢复旧版')
            self.assertEqual(self.版本(), 'old')
            self.assertTrue(list(self.根.glob('.himind-install-*')))
            状态['后台'] = 'old'
            return True
        输出 = io.StringIO()
        with patch('安装应用.停用', side_effect=停到一半), patch('安装应用.启动', side_effect=恢复旧版), redirect_stdout(输出):
            with self.assertRaisesRegex(RuntimeError, '模拟停用命令超时'):
                安装(self.来源, self.目标, self.资料库, 18091)
        self.assertEqual(调用, ['旧服务已停', '恢复旧版'])
        self.assertEqual(状态['后台'], 'old')
        self.assertEqual(self.版本(), 'old')
        self.assertIn('停用旧版', 输出.getvalue())
        self.assertIn('后台已启动', 输出.getvalue())
        self.assertEqual(list(self.根.glob('.himind-install-*')), [])
        self.assertFalse((self.根 / '.已安装.app.安装中').exists())

    def test_新后台失败且旧包移回失败时保留救援包并报告目录(self):
        移动 = Path.rename
        def 移回时出错(路径, 目标):
            if 路径.name == 'old.app':
                raise OSError('模拟旧包无法移回')
            return 移动(路径, 目标)
        with patch('安装应用.停用'), patch('安装应用.启动', side_effect=RuntimeError('模拟新版启动失败')), patch.object(Path, 'rename', 移回时出错):
            with self.assertRaisesRegex(RuntimeError, '恢复文件保留在') as 错误:
                安装(self.来源, self.目标, self.资料库, 18091)
        救援目录 = list(self.根.glob('.himind-install-*'))
        self.assertEqual(len(救援目录), 1)
        self.assertIn(str(救援目录[0]), str(错误.exception))
        with (救援目录[0] / 'old.app/Contents/Info.plist').open('rb') as 文件:
            self.assertEqual(plistlib.load(文件)['HimindBuild'], 'old')
        self.assertFalse((self.根 / '.已安装.app.安装中').exists())

    def test_正式后台先解除系统保活再等进程退出(self):
        清单 = self.目标 / 'Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist'
        清单.parent.mkdir(parents=True)
        清单.write_bytes(plistlib.dumps({'Label': 'com.suxingxing.himind.agent'}))
        外框 = self.运行(self.目标, 'Shell')
        后台 = self.运行(self.目标)
        运行命令 = subprocess.run
        def 系统命令(参数, **选项):
            if 参数[1:] == ['--agent-service', 'stop']:
                self.assertEqual(外框.wait(timeout=3), -15)
                self.assertIsNone(后台.poll())
                return subprocess.CompletedProcess(参数, 0)
            return 运行命令(参数, **选项)
        with patch('安装进程.subprocess.run', side_effect=系统命令) as 系统:
            停用(self.目标, None)
        系统.assert_any_call([str(self.目标 / 'Contents/MacOS/Shell'), '--agent-service', 'stop'], check=True, timeout=20)
        self.assertEqual(后台.wait(timeout=3), -15)

    def test_没有随包登录项的旧应用只按路径退出不用新版命令(self):
        外框 = self.运行(self.目标, 'Shell')
        后台 = self.运行(self.目标)
        运行命令 = subprocess.run
        def 系统命令(参数, **选项):
            self.assertNotIn('--agent-service', 参数)
            return 运行命令(参数, **选项)
        with patch('安装进程.subprocess.run', side_effect=系统命令):
            停用(self.目标, None)
        self.assertEqual(外框.wait(timeout=3), -15)
        self.assertEqual(后台.wait(timeout=3), -15)

    def test_正式版装好以后另开一个窗口不交给后台(self):
        # 后台开着 NSApplication（不露面，接住「打开 himind」，docs/adr/0013），系统把它也当成 himind：不加 -n，open 以为 himind 已经开着，窗口不开（2026-11-19 装 v0.4.102 时撞上）
        清单 = self.目标 / 'Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist'
        清单.parent.mkdir(parents=True)
        清单.write_bytes(plistlib.dumps({'Label': 'com.suxingxing.himind.agent'}))
        with patch('安装进程.subprocess.run', return_value=subprocess.CompletedProcess([], 0)) as 系统, patch('安装进程.等新版'):
            self.assertTrue(启动(self.目标, self.资料库, None))
        系统.assert_any_call(['/usr/bin/open', '-n', '-g', str(self.目标)], check=True)

    def test_资料库照第一次打开时记的位置找(self):
        # 第 1 段第 36 张：用户选了别处，升级前备份照旧备那个（防：照「文稿」找不到核心库，悄悄不备份）
        家 = self.根 / '家'
        self.assertEqual(记着的资料库(家), 家 / 'Documents/himind资料库', '没记过：「文稿」里那个')
        记录 = 位置记录(家)
        记录.parent.mkdir(parents=True)
        for 写的, 应该 in [('~/资料/himind资料库\n', 家 / '资料/himind资料库'), ('/Volumes/外接盘/himind资料库\n', Path('/Volumes/外接盘/himind资料库')),
                         ('资料/himind资料库\n', 家 / 'Documents/himind资料库'), ('', 家 / 'Documents/himind资料库')]:
            记录.write_text(写的, encoding='utf-8')
            with self.subTest(写的=写的):
                self.assertEqual(记着的资料库(家), 应该)
        # 和外框、后台认的是同一个文件（防：一边改了位置，另一边还找原来的）
        源 = (Path(__file__).resolve().parent.parent / 'app/Sources/Shared/LibraryLocation.swift').read_text(encoding='utf-8')
        self.assertIn(f'"{位置记录(Path()).as_posix()}"', 源)

    def test_这台Mac上头一回装的正式版只打开窗口不登记后台(self):
        # 防：先登记了后台，后台在「文稿」里建好资料库，窗口就不问资料库放哪了
        记录 = 位置记录(self.根 / '家')
        self.assertTrue(要先问放哪(None, False, 记录))
        self.assertFalse(要先问放哪(None, True, 记录), '这一版以前装的：照旧登记后台，后台开起来补记位置')
        self.assertFalse(要先问放哪(18091, False, 记录), '检查版照旧开后台')
        记录.parent.mkdir(parents=True)
        记录.write_text('~/Documents/himind资料库\n', encoding='utf-8')
        self.assertFalse(要先问放哪(None, False, 记录), '选过位置的（删了应用重装）不再问')
        with patch('安装进程.subprocess.run', return_value=subprocess.CompletedProcess([], 0)) as 系统:
            打开窗口(self.目标)
        系统.assert_called_once_with(['/usr/bin/open', '-n', '-g', str(self.目标)], check=True)

    def test_恢复没有管理入口的旧应用时说明手动恢复而不调用不存在的命令(self):
        with patch('安装进程.subprocess.run') as 系统, self.assertRaisesRegex(RuntimeError, '重新打开旧应用恢复后台'):
            启动(self.目标, self.资料库, None)
        系统.assert_not_called()

    def test_签名核对失败不退出旧进程不备份不替换(self):
        旧 = self.运行(self.目标)
        with patch('安装应用.验证', side_effect=ValueError('签名不对')), self.assertRaisesRegex(ValueError, '签名不对'):
            安装(self.来源, self.目标, self.资料库, 18091)
        self.assertIsNone(旧.poll())
        self.assertEqual(self.版本(), 'old')
        self.assertFalse((self.资料库 / '数据库/升级前备份').exists())


if __name__ == '__main__':
    unittest.main()

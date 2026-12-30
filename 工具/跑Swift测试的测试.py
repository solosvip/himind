"""跑Swift测试：修改时间只跟内容走；留在临时文件夹里的认得出。"""
import contextlib
import io
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import 跑Swift测试 as 跑


class 跑Swift测试(unittest.TestCase):
    def test_修改时间只跟内容走(self):
        with tempfile.TemporaryDirectory() as 夹:
            仓库 = Path(夹)
            git = lambda *参数: subprocess.run(['git', '-C', 夹, '-c', 'core.hooksPath=/dev/null', '-c', 'user.name=x', '-c', 'user.email=x@x', *参数],
                                            check=True, stdout=subprocess.PIPE)
            (仓库 / 'app/Sources').mkdir(parents=True)
            甲, 乙, 外 = 仓库 / 'app/Sources/甲.swift', 仓库 / 'app/Sources/b c.swift', 仓库 / '外面.txt'
            甲.write_text('let a = 1\n'), 乙.write_text('let b = 1\n'), 外.write_text('x')
            git('init', '-q'), git('add', '.')
            现在 = 外.stat().st_mtime
            self.assertEqual(跑.还原时间(仓库), 2)
            头一回 = 甲.stat().st_mtime, 乙.stat().st_mtime
            self.assertNotEqual(*头一回, '内容不一样，时间不一样')
            self.assertLess(max(头一回), 1_300_000_000, '都在过去，比任何一次编译早')
            self.assertEqual(外.stat().st_mtime, 现在, 'app 外面的不动')
            os.utime(甲), 乙.write_text('let b = 2\n'), git('add', '.')
            跑.还原时间(仓库)
            self.assertEqual(甲.stat().st_mtime, 头一回[0], '内容没变，时间回到原来那个')
            self.assertNotEqual(乙.stat().st_mtime, 头一回[1], '内容变了，时间跟着变，编译器才会重编它')

            跑.挑.只留({甲: 'let a = 1\n@Test func one() {}\n'}, set(), {甲})
            跑.还原时间(仓库)
            摘过的 = 甲.stat().st_mtime
            self.assertNotEqual(摘过的, 头一回[0], '防：上一回编的是整份的，这一回只剩小工具，时间一样就认成没变、不重编')
            跑.还原时间(仓库)
            self.assertEqual(甲.stat().st_mtime, 摘过的, '两回都摘过的，时间也一样，不用重编')

    def test_每台合起来一组不少_每个文件都有人编(self):
        """防：测试文件哪一台都没编进去、哪一台都没跑，检查照样全绿。拿仓库里真的测试文件算。"""
        组们, 份们, _, 每份 = 跑.分好的份(7)
        self.assertEqual(sorted(sum(份们, [])), sorted(组们))
        全部 = set(跑.挑.读源码(跑.应用 / 'Tests/AgentTests'))
        self.assertEqual(set().union(*(整份的 | 小份的 for 整份的, 小份的 in 每份)), 全部)

    def test_每台只编自己那一份_帮手没有一带一长串(self):
        """防：公共的帮手哪天又用起某份测试里的东西，七台就都带着它和它用到的一长串编（2026-12-23 每台编了三四成，慢半分钟）。"""
        源码们, 每份 = 跑.挑.读源码(跑.应用 / 'Tests/AgentTests'), 跑.分好的份(7)[3]
        几行 = lambda 源码: sum(1 for 行 in 源码.split('\n') if 行.strip())
        每台 = [sum(几行(源码们[一]) for 一 in 整份的) + sum(几行(跑.挑.只剩小工具(源码们[一])) for 一 in 小份的) for 整份的, 小份的 in 每份]
        self.assertLess(max(每台), sum(map(几行, 源码们.values())) * 0.3, 每台)

    def test_规模那几台要的组都认得出(self):
        组们 = 跑.照源码()[0]
        for i in (1, 2, 3):
            self.assertEqual({f'AgentTests.{组}' for 组 in 跑.规模.用到的组(i)} - 组们.keys(), set(), '规模那几台要的组都认得出')
        for 参数, _ in 跑.规模.活.values():
            组, _, 函数 = 参数[参数.index('--filter') + 1].replace('.', '/').partition('/')
            条们 = {条.split('.')[-1] for 条 in 组们[f'AgentTests.{组}']}
            self.assertTrue(not 函数 or 函数 in 条们, f'规模要量的 {组}.{函数} 改名了，再跑就是一条都没跑')

    def test_写死的分工_台数对得上也还匀(self):
        """防：改了台数忘了重分，表里写死的全不认，又变回加一条测试全员重排；或者早就分得一头沉了没人管。"""
        工作流 = (跑.工具.parent / '.github/workflows/检查-后台.yml').read_text(encoding='utf-8')
        几台 = len(re.search(r'\n        share: \[([^\]]+)\]', 工作流)[1].split(', '))
        self.assertGreater(len(跑.分法.读分台(跑.表文件.read_text(encoding='utf-8'), 几台)), 200, f'先跑：跑Swift测试.py 重分 {几台}')
        self.assertFalse(跑.分得不匀(跑.分好的份(几台)[2]), f'先跑：跑Swift测试.py 重分 {几台}')

    def test_没分到共用那几组的机器_不编它们(self):
        """防：每台都把「共用」那几份编一遍，跑不到 0.1 秒的检查让七台各多等四五秒；或者反过来，分到的那台也没编，一条没跑。"""
        几份 = 跑.分好的份(7)[1]
        for i, 组们 in enumerate(几份, 1):
            self.assertEqual(跑.有共用的(['后台', f'{i}/7']), any(组.startswith('SharedTests.') for 组 in 组们))
        self.assertEqual(sum(跑.有共用的(['后台', f'{i}/7']) for i in range(1, 8)), 1, '「共用」那几组要在同一台上，先跑：跑Swift测试.py 重分 7')
        self.assertFalse(跑.有共用的(('后台规模', '1/3')))
        with mock.patch.object(跑, '编', lambda *参数: 参数):
            self.assertEqual(跑.主(['编', '测试', '后台', '3/7']), ('测试', '后台', '3/7'))
        动作 = (跑.工具.parent / '.github/actions/备后台机器/action.yml').read_text(encoding='utf-8')
        self.assertIn('跑Swift测试.py 编 ${SHARE:+测试 $SHARE} $WHAT', 动作)

    def test_一条都没挑到_不算过(self):
        with mock.patch.object(跑, '名单', lambda 开头: {}), contextlib.redirect_stdout(io.StringIO()) as 印的:
            self.assertEqual(跑.跑外框的('AgentTests.没有这组'), 1)
        self.assertIn('没有名字以「AgentTests.没有这组」开头的测试', 印的.getvalue())

    def test_合进主线后存的_正好是PR上每台要取的(self):
        """防：检查-后台.yml 里改了台数，合并后备料.yml 忘了跟着改，那几台从此每个 PR 都从头编，还没人看得出来。"""
        工作流 = 跑.工具.parent / '.github/workflows'
        查 = '\n'.join(份.read_text(encoding='utf-8') for 份 in sorted(工作流.glob('检查*.yml')))
        备 = (工作流 / '合并后备料.yml').read_text(encoding='utf-8')
        要取的 = []
        for 段, 组 in (('backend', '后台'), ('backend_scale', '后台规模')):
            几台 = re.search(rf'\n  {段}:\n.*?\n        share: \[([^\]]+)\]', 查, re.S)[1].split(', ')
            要取的 += [f'{组} {i}/{len(几台)}' for i in 几台]
        self.assertEqual(re.search(r'\n        part: \[([^\]]+)\]', 备)[1].split(', '), 要取的)
        for 一 in 要取的:
            with mock.patch.object(跑, '只留', lambda 哪份: 哪份):
                self.assertEqual(跑.主(['只留', *一.split()]), (['规模'] if '规模' in 一 else []) + [一.split()[1]])

    def test_只要程序的机器_合并后也存一份给它们接着编(self):
        """防：它们取到的是跑测试那几台编到一半的，配方不一样，改一处也要编四五十秒，检查照样全绿、没人看得出来（2026-12-23）。"""
        github = 跑.工具.parent / '.github'
        self.assertIn("with: { what: 程序, save: 'yes' }", (github / 'workflows/合并后备料.yml').read_text(encoding='utf-8'))
        动作 = (github / 'actions/备后台机器/action.yml').read_text(encoding='utf-8')
        self.assertEqual(set(re.findall(r'swift-linux-\$\{\{ (.+?) \}\}-', 动作)), {"inputs.share || inputs.what || '全'"})

    def test_占满处理器的_等别的都跑完再跑(self):
        """防：它单独跑 1 秒，和别的一起跑要二十到五十秒，同一台上两百条全跟着慢；改了名字没跟着改，又悄悄变回一起跑。"""
        组们 = 跑.照源码()[0]
        for 名 in 跑.占满机器的.split('|'):
            self.assertIn(f'AgentTests.{名}', 组们)
        一起, 最后 = 跑.先后({'AgentTests.CancelRightAwayTests.cancelled()', 'AgentTests.RestoreTests.restores()'})
        self.assertEqual((一起, 最后), ({'AgentTests.RestoreTests.restores()'}, {'AgentTests.CancelRightAwayTests.cancelled()'}))

    def test_一个下载源连不上_马上换另一个(self):
        """防：一台机器连不上头一个源，干等几分钟，整轮检查陪着它等。"""
        问过 = []

        def 开(地址, timeout):
            问过.append((地址.split('/')[2], timeout))
            if len(问过) == 1:
                raise TimeoutError('timed out')
            return io.BytesIO(b'ok')
        with mock.patch.object(跑.urllib.request, 'urlopen', 开), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(跑.下('stb_image.h'), b'ok')
        self.assertEqual(问过, [('raw.githubusercontent.com', 5), ('cdn.jsdelivr.net', 5)])

    def test_留在临时文件夹里的认得出(self):
        with tempfile.TemporaryDirectory() as 夹, mock.patch.dict(os.environ, {'TMPDIR': 夹}):
            # himind-shots 是「盯着跑」停掉时抓的现场：防卡住的那一回再多报一样「留下了临时文件」，看的人以为有两处毛病
            for 名 in ('himind-search-scale-1', 'semantic-x', 'himind-检查版-1', 'himind-后台-2', f'himind-tests-{os.getpid()}', 'himind-tests-99999999',
                      '别人的', 'himind-shots'):
                (Path(夹) / 名).mkdir()
            self.assertEqual(跑.临时留下的(), ['himind-search-scale-1', 'himind-tests-99999999', 'semantic-x'])


if __name__ == '__main__':
    unittest.main()

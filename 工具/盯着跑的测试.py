"""盯着跑：一行一行吐出来、卡住时说出是哪条并停掉、取消时连命令一起停、退出码照命令的。"""
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

工具 = Path(__file__).resolve().parent
盯着跑 = [sys.executable, str(工具 / '盯着跑.py')]


def 子命令(代码):
    return [sys.executable, '-c', 代码]


def 还活着(进程号):
    try:
        os.kill(进程号, 0)
        return True
    except ProcessLookupError:
        return False


def 走了(进程号, 最多等=30):
    """停掉的信号发出去了，系统收走那个进程还要一会儿，没收走的也算在（电脑忙时不止一眨眼，2026-12-23 #669 的 CI 碰到）：
    等它走，到点还在才是没停掉。"""
    截止 = time.monotonic() + 最多等
    while 还活着(进程号):
        if time.monotonic() > 截止:
            return False
        time.sleep(0.1)
    return True


class 盯着跑测试(unittest.TestCase):
    def test_退出码和输出照命令的(self):
        结果 = subprocess.run(盯着跑 + ['5', '--'] + 子命令('print("第一行"); raise SystemExit(3)'),
                            capture_output=True, text=True, timeout=30)
        self.assertEqual(结果.returncode, 3)
        self.assertIn('第一行', 结果.stdout)

    def test_命令印完就退出时还没读走的也照样印出来(self):
        # 防：命令印完马上退出、盯着跑还没来得及读，系统在命令关掉假终端时把没读走的整个丢掉，一个字都印不出来、退出码照样对
        # （待定第 118 张：CI 里机器挤时碰到两回）。系统平常会等这边读完再让命令退出，但这一等会被跳过：
        # 这里让盯着跑停住半秒，命令印一行、把输出设成不等，就退出——原来回回一个字没有
        代码 = ('import fcntl, os, signal, subprocess\n'
              '父 = os.getppid()\n'
              'subprocess.Popen(["/bin/sh", "-c", f"sleep 0.5; kill -CONT {父}"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, '
              'stderr=subprocess.DEVNULL, start_new_session=True)\n'
              'os.kill(父, signal.SIGSTOP)\n'
              'print("退出前印的一行", flush=True)\n'
              'fcntl.fcntl(1, fcntl.F_SETFL, fcntl.fcntl(1, fcntl.F_GETFL) | os.O_NONBLOCK)\n'
              'raise SystemExit(5)')
        结果 = subprocess.run(盯着跑 + ['10', '--'] + 子命令(代码), capture_output=True, text=True, timeout=30)
        self.assertEqual(结果.returncode, 5, 结果.stderr)
        self.assertIn('退出前印的一行', 结果.stdout)

    def test_命令退了它起的进程还开着假终端也不干等(self):
        # 改成盯着跑自己一直拿着假终端以后，读不到头了，改看命令退没退：命令退了就收尾，不等它起的、还没退的进程
        代码 = ('import subprocess\n'
              'print("它起的进程", subprocess.Popen(["/bin/sleep", "30"], start_new_session=True).pid)\n'
              'print("命令自己印的")')
        开始 = time.monotonic()
        结果 = subprocess.run(盯着跑 + ['20', '--'] + 子命令(代码), capture_output=True, text=True, timeout=60)
        用时 = time.monotonic() - 开始
        for 行 in 结果.stdout.splitlines():
            if 行.startswith('它起的进程 '):
                os.kill(int(行.split()[1]), signal.SIGKILL)
        self.assertLess(用时, 10)
        self.assertEqual(结果.returncode, 0, 结果.stderr)
        self.assertIn('命令自己印的', 结果.stdout)

    def test_起不来的命令说一声(self):
        结果 = subprocess.run(盯着跑 + ['5', '--', '/没有这个程序'], capture_output=True, text=True, timeout=30)
        self.assertEqual(结果.returncode, 127)
        self.assertIn('起不来', 结果.stdout + 结果.stderr)

    def test_一行一行吐出来不攒块(self):
        # 写到管道时 Python 自己会攒着，要到退出才吐；在假终端里一行一行写。
        # 比先后，不掐时间（待定第 216 张：电脑忙时起 Python 就要两三秒）：命令印完第一行就等着，这边读到了才放它往下走；
        # 攒着块的话第一行一直不来，命令等满 20 秒自己说「没等到」
        with tempfile.TemporaryDirectory() as 夹:
            读到了 = Path(夹) / '读到了'
            代码 = ('import pathlib, time\n'
                  'print("先到的一行")\n'
                  '到点 = time.monotonic() + 20\n'
                  f'while not pathlib.Path({str(读到了)!r}).exists() and time.monotonic() < 到点: time.sleep(0.02)\n'
                  'print("接着印的" if time.monotonic() < 到点 else "没等到")')
            进程 = subprocess.Popen(盯着跑 + ['40', '--'] + 子命令(代码), stdout=subprocess.PIPE, text=True)
            第一行 = 进程.stdout.readline()
            读到了.touch()
            剩下的, _ = 进程.communicate(timeout=60)
        self.assertIn('先到的一行', 第一行)
        self.assertIn('接着印的', 剩下的, '第一行要等命令跑完才出来，说明还在攒块')

    def test_跳过的测试不让它出错(self):
        # Swift 的测试跳过时写「➜ Test "某条" skipped: "原因"」：CI 第一回真跑时就碰到，读跳过的那一行出错、整段算没通过
        代码 = ('print(\'➜ Suite 规模测试 skipped: "用 跑检查.sh 后台规模 跑"\'); '
              'print(\'➜ Test "跳过的那条" skipped: "用 跑检查.sh 后台规模 跑"\'); '
              'print(\'◇ Test "跑完的那条"() started.\'); print(\'✔ Test "跑完的那条"() passed after 0.1 seconds.\')')
        结果 = subprocess.run(盯着跑 + ['5', '--'] + 子命令(代码), capture_output=True, text=True, timeout=30)
        self.assertEqual(结果.returncode, 0, 结果.stderr)
        self.assertNotIn('Traceback', 结果.stderr)
        self.assertIn('跑完的那条', 结果.stdout)

    def test_卡住时说出哪条还没跑完并停掉(self):
        with tempfile.TemporaryDirectory() as 临时:
            号码 = Path(临时) / '进程号'
            代码 = (f'import os, time; open({str(号码)!r}, "w").write(str(os.getpid())); '
                  'print(\'◇ Test "跑完的那条"() started.\'); print(\'✔ Test "跑完的那条"() passed after 0.1 seconds.\'); '
                  'print(\'◇ Test "卡住的那条"() started.\', flush=True); time.sleep(120)')
            开始 = time.monotonic()
            现场 = Path(临时) / '现场'
            # 不在 CI 里的样子：CI 里跑这条测试时环境里本来就有 GITHUB_ACTIONS，拿掉
            不在CI = {名: 值 for 名, 值 in os.environ.items() if 名 != 'GITHUB_ACTIONS'}
            结果 = subprocess.run(盯着跑 + ['1', '--'] + 子命令(代码), capture_output=True, text=True, timeout=60,
                                env={**不在CI, 'HIMIND_STALL_SCENE': str(现场)})
            self.assertLess(time.monotonic() - 开始, 20)
            self.assertEqual(结果.returncode, 124)
            停下 = next(行 for 行 in 结果.stdout.splitlines() if '还没跑完的' in 行)
            self.assertIn('"卡住的那条"()', 停下)
            self.assertNotIn('跑完的那条', 停下)
            self.assertTrue(走了(int(号码.read_text())), '卡住的命令没被停掉')
            # 停掉之前抓了现场（待定 92）：抓到了说在哪；抓不到也说一声，照样停
            self.assertTrue(any('各线程停在哪' in 行 for 行 in 结果.stdout.splitlines()), 结果.stdout)
            # 不在 CI 里不叫 sudo（用户自己的 Mac 上不悄悄用管理员身份跑东西）
            self.assertEqual(list(现场.glob('*-任务.txt')), [], 结果.stdout)

    def test_CI里卡住时再抓一份各任务在等什么(self):
        # 待定 155：线程一条没在干活、二十几条检查一起停住，sample 看不出卡在哪个 await；
        # GitHub 的机器上免密 sudo，叫 swift-inspect 印出每个任务等在哪、排队那个 actor 什么状态。这里用假 sudo 记下叫了什么
        with tempfile.TemporaryDirectory() as 临时:
            假的 = Path(临时) / 'bin'
            假的.mkdir()
            (假的 / 'sudo').write_text('#!/bin/sh\necho "假的 sudo $*"\n')
            (假的 / 'sudo').chmod(0o755)
            现场 = Path(临时) / '现场'
            代码 = 'print(\'◇ Test "卡住的那条"() started.\', flush=True); import time; time.sleep(120)'
            结果 = subprocess.run(盯着跑 + ['1', '--'] + 子命令(代码), capture_output=True, text=True, timeout=90,
                                env={**os.environ, 'HIMIND_STALL_SCENE': str(现场), 'GITHUB_ACTIONS': 'true',
                                     'PATH': f'{假的}:{os.environ["PATH"]}'})
            self.assertEqual(结果.returncode, 124)
            任务 = list(现场.glob('*-任务.txt'))
            self.assertTrue(任务, 结果.stdout)
            self.assertIn('假的 sudo -n swift-inspect dump-concurrency', 任务[0].read_text())
            self.assertTrue(any('各任务在等什么' in 行 for 行 in 结果.stdout.splitlines()), 结果.stdout)

    def test_收到取消时连命令一起停(self):
        with tempfile.TemporaryDirectory() as 临时:
            号码 = Path(临时) / '进程号'
            代码 = f'import os, time; open({str(号码)!r}, "w").write(str(os.getpid())); print("在跑", flush=True); time.sleep(120)'
            进程 = subprocess.Popen(盯着跑 + ['60', '--'] + 子命令(代码), stdout=subprocess.PIPE, text=True)
            self.assertIn('在跑', 进程.stdout.readline())
            进程.send_signal(signal.SIGTERM)
            输出, _ = 进程.communicate(timeout=30)
            self.assertEqual(进程.returncode, 130)
            self.assertIn('收到取消', 输出)
            self.assertTrue(走了(int(号码.read_text())), '取消以后命令还在跑')

    def test_正在往外写时收到取消也照样停下(self):
        # 防：取消正赶上盯着跑把命令的输出往外写，处理取消时再写同一个输出口，Python 报「reentrant call」崩掉，
        # 退出码成了 1、没印「收到取消」（待定 91：CI 里机器挤时碰到过；命令一直大量输出时旧写法回回如此）
        for _ in range(3):
            进程 = subprocess.Popen(盯着跑 + ['60', '--'] + 子命令('import sys\nwhile True: sys.stdout.write("x" * 200 + "\\n")'),
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            进程.stdout.read(100000)
            进程.send_signal(signal.SIGTERM)
            输出, 错 = 进程.communicate(timeout=30)
            self.assertEqual(进程.returncode, 130, 错.decode(errors='replace')[-300:])
            self.assertIn('收到取消', 输出.decode(errors='replace'))

    def test_命令先被停掉再收到取消也不报错(self):
        # 检查被取消时，跑检查.sh 先停掉最里面的进程，再停盯着跑
        with tempfile.TemporaryDirectory() as 临时:
            号码 = Path(临时) / '进程号'
            代码 = f'import os, time; open({str(号码)!r}, "w").write(str(os.getpid())); print("在跑", flush=True); time.sleep(120)'
            进程 = subprocess.Popen(盯着跑 + ['60', '--'] + 子命令(代码), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            self.assertIn('在跑', 进程.stdout.readline())
            # 两个信号紧挨着发：盯着跑处理取消时，命令已经死了、还没被收走（只剩僵尸）
            os.kill(int(号码.read_text()), signal.SIGTERM)
            进程.send_signal(signal.SIGTERM)
            _, 报错 = 进程.communicate(timeout=30)
            self.assertIn(进程.returncode, (130, -15, 143, 1))
            self.assertNotIn('Traceback', 报错)

    def test_卡住时命令另开一组起的进程也一起停(self):
        # 待定 162：SwiftPM 起真正跑检查的 swiftpm-testing-helper 时给了它自己的进程组，整组停不到它，swift test 一停它就成了孤儿接着挂着
        with tempfile.TemporaryDirectory() as 临时:
            号码 = Path(临时) / '另一组的进程号'
            代码 = ('import subprocess, time; 子 = subprocess.Popen(["sleep", "120"], start_new_session=True); '
                  f'open({str(号码)!r}, "w").write(str(子.pid)); '
                  'print(\'◇ Test "卡住的那条"() started.\', flush=True); time.sleep(120)')
            结果 = subprocess.run(盯着跑 + ['1', '--'] + 子命令(代码), capture_output=True, text=True, timeout=60,
                                env={**{名: 值 for 名, 值 in os.environ.items() if 名 != 'GITHUB_ACTIONS'}, 'HIMIND_STALL_SCENE': str(Path(临时) / '现场')})
            self.assertEqual(结果.returncode, 124)
            另一组 = int(号码.read_text())
            停了 = 走了(另一组)
            if not 停了:
                os.kill(另一组, signal.SIGKILL)
            self.assertTrue(停了, '命令另开一组起的进程没跟着停')


if __name__ == '__main__':
    unittest.main()

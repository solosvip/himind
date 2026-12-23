"""应用签名的唯一入口；只接受项目约定的 Developer ID，不创建证书、不更换身份。"""
import hashlib
import plistlib
import re
import subprocess
import sys
from pathlib import Path

# 仓库是公开的，不写证书上的真名：这里只留约定那张证书全名的指纹（SHA-256），全名到这台电脑的钥匙串里找，指纹对得上才用
约定的指纹 = 'b4f6661aa1d8e9c28f877666e177921f71bf63268b8cb2ce9024023bd4d95dd9'
正式编号 = 'com.suxingxing.himind'
检查编号 = 正式编号 + '.check'


def 约定的证书():
    """钥匙串里约定好的那张证书的全名；没有、不受信任就停，不拿别的顶。"""
    输出 = subprocess.check_output(['security', 'find-identity', '-v', '-p', 'codesigning'], text=True)
    for 全名 in re.findall(r'"([^"]+)"', 输出):
        if hashlib.sha256(全名.encode()).hexdigest() == 约定的指纹:
            return 全名
    raise RuntimeError('钥匙串里没有约定的那张 Developer ID 证书，或它不受信任；停止，请用户处理，不换证书')


def 清单(应用: Path):
    with (应用 / 'Contents/Info.plist').open('rb') as 文件:
        return plistlib.load(文件)


def 验证(应用: Path, 编号: str, 齐全: bool = True):
    """齐全：要装的新版里后台、备份程序一个不能少；已经装着的旧版只核对它带着的（v0.4.102 以前的没有 restic，
    照新版的要求核对旧版，第一次升级就永远过不去——2026-11-19 装 v0.4.102 时撞上的）。"""
    if 编号 not in (正式编号, 检查编号) or 清单(应用).get('CFBundleIdentifier') != 编号:
        raise ValueError('应用编号不对，停止安装')
    # 同时核对 Apple 信任链、证书全名、团队（全名末尾括号里那一段）、应用编号；不能只看「签名存在」。
    证书 = 约定的证书()
    要求 = (f'anchor apple generic and certificate leaf[subject.CN] = "{证书}" '
          f'and certificate leaf[subject.OU] = "{证书[-11:-1]}" and identifier "{编号}"')
    subprocess.run(['codesign', '--verify', '--deep', '--strict', '-R', '=' + 要求, str(应用)], check=True)
    for 文件名, 标识 in (('Agent', 编号 + '.agent'), ('restic', 编号 + '.restic')):
        文件 = 应用 / 'Contents/MacOS' / 文件名
        if not 文件.exists():
            if 齐全:
                raise ValueError(f'应用里少了 {文件名}，停止安装')
            continue
        subprocess.run(['codesign', '--verify', '--strict', '-R', '=' + 要求.replace(f'identifier "{编号}"', f'identifier "{标识}"'),
                        str(文件)], check=True)


def 签名(应用: Path):
    证书 = 约定的证书()
    编号 = 清单(应用)['CFBundleIdentifier']
    if 编号 not in (正式编号, 检查编号):
        raise ValueError('只给 himind 或检查版签名')
    # 里面的先签、应用最后签；备份程序 restic 是 restic 官方编好的，和 himind 一起重新签（第 27 张工单）
    for 文件, 标识 in [(应用 / 'Contents/MacOS/restic', 编号 + '.restic'), (应用 / 'Contents/MacOS/Agent', 编号 + '.agent'), (应用, 编号)]:
        subprocess.run(['codesign', '--force', '--sign', 证书, '--options', 'runtime', '--timestamp=none',
                        '--identifier', 标识, str(文件)], check=True)
    验证(应用, 编号)


if __name__ == '__main__':
    try:
        if sys.argv[1:] == ['证书']:
            约定的证书()
        elif len(sys.argv) == 3 and sys.argv[1] == '签名':
            签名(Path(sys.argv[2]))
        else:
            raise ValueError('用法：应用签名.py 证书 | 签名 <应用路径>')
    except (ValueError, RuntimeError, subprocess.CalledProcessError) as 错误:
        sys.exit(str(错误))

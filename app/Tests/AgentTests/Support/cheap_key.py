"""把一份 restic 备份里的一把钥匙换成最轻的，只给检查用（BackupTests 里包在 restic 外面的那层叫它）。

restic 从密码算出钥匙时故意算很久（防人猜密码），每回打开备份都要花半秒；一条备份的检查要开二三十回。算多重写在钥匙文件里
（N、r、p），restic 自己没有开关调它。这里先让 restic 用密码把总钥匙拿出来，再用最轻的强度重新锁一遍、照它的写法存回去：
密码、总钥匙、备份里的内容都没变，密码错了照样打不开，只是不用再等。

用法：RESTIC_PASSWORD=密码 /usr/bin/python3 cheap_key.py <restic 程序> <备份文件夹> <钥匙文件名>
只用 Python 自带的东西（3.9 起）；加密照 restic 的写法：AES-256-CTR 加密、Poly1305-AES 防改、scrypt 从密码算钥匙。
"""
import base64
import hashlib
import json
import os
import struct
import subprocess
import sys

COST = 2  # scrypt 的 N，最小就是 2；r、p 都是 1


def substitution():
    box = [0] * 256
    p = q = 1
    while True:
        p ^= ((p << 1) & 255) ^ (0x1B if p & 0x80 else 0)
        q ^= q << 1
        q ^= q << 2
        q ^= q << 4
        q &= 255
        q ^= 0x09 if q & 0x80 else 0
        turned = q
        for shift in range(1, 5):
            turned ^= (q << shift | q >> (8 - shift)) & 255
        box[p] = turned ^ 0x63
        if p == 1:
            break
    box[0] = 0x63
    return box


BOX = substitution()


def double(value):
    return (value << 1) ^ (0x11B if value & 0x80 else 0)


def round_keys(key):
    size = len(key) // 4
    words = [list(key[i * 4:i * 4 + 4]) for i in range(size)]
    constant = 1
    for i in range(size, 4 * (size + 7)):
        word = list(words[-1])
        if i % size == 0:
            word = [BOX[b] for b in word[1:] + word[:1]]
            word[0] ^= constant
            constant = double(constant)
        elif size > 6 and i % size == 4:
            word = [BOX[b] for b in word]
        words.append([a ^ b for a, b in zip(words[i - size], word)])
    return [sum(words[i:i + 4], []) for i in range(0, len(words), 4)]


def aes(keys, block):
    state = [a ^ b for a, b in zip(block, keys[0])]
    for number, key in enumerate(keys[1:], 1):
        state = [BOX[state[(i + 4 * (i % 4)) % 16]] for i in range(16)]
        if number < len(keys) - 1:
            mixed = []
            for column in range(0, 16, 4):
                a = state[column:column + 4]
                mixed += [double(a[i]) ^ a[(i + 1) % 4] ^ double(a[(i + 1) % 4]) ^ a[(i + 2) % 4] ^ a[(i + 3) % 4] for i in range(4)]
            state = mixed
        state = [a ^ b for a, b in zip(state, key)]
    return bytes(state)


QUARTERS = ((0, 4, 8, 12), (5, 9, 13, 1), (10, 14, 2, 6), (15, 3, 7, 11), (0, 1, 2, 3), (5, 6, 7, 4), (10, 11, 8, 9), (15, 12, 13, 14))


def salsa(block):
    first = struct.unpack('<16I', block)
    x = list(first)
    for _ in range(4):
        for a, b, c, d in QUARTERS:
            for to, one, two, shift in ((b, a, d, 7), (c, b, a, 9), (d, c, b, 13), (a, d, c, 18)):
                total = (x[one] + x[two]) & 0xFFFFFFFF
                x[to] ^= ((total << shift) | (total >> (32 - shift))) & 0xFFFFFFFF
    return struct.pack('<16I', *[(a + b) & 0xFFFFFFFF for a, b in zip(x, first)])


def xor(a, b):
    return bytes(m ^ n for m, n in zip(a, b))


def mix(block):
    first = salsa(xor(block[64:], block[:64]))
    return first + salsa(xor(first, block[64:]))


def scrypt(password, salt, cost, size):
    """r、p 都是 1 的 scrypt"""
    block = hashlib.pbkdf2_hmac('sha256', password, salt, 1, 128)
    kept = []
    for _ in range(cost):
        kept.append(block)
        block = mix(block)
    for _ in range(cost):
        block = mix(xor(block, kept[struct.unpack('<I', block[64:68])[0] % cost]))
    return hashlib.pbkdf2_hmac('sha256', password, block, 1, size)


def seal(key, plain):
    """照 restic 锁一段东西：前面是随机数，中间是密文，后面是防改的 16 个字节"""
    encrypt, tag = round_keys(key[:32]), round_keys(key[32:48])
    r = int.from_bytes(key[48:64], 'little') & 0x0FFFFFFC0FFFFFFC0FFFFFFC0FFFFFFF
    nonce = os.urandom(16)
    counter = int.from_bytes(nonce, 'big')
    locked = b''
    for i in range(0, len(plain), 16):
        locked += xor(plain[i:i + 16], aes(encrypt, ((counter + i // 16) % (1 << 128)).to_bytes(16, 'big')))
    total = 0
    for i in range(0, len(locked), 16):
        total = (total + int.from_bytes(locked[i:i + 16] + b'\x01', 'little')) * r % ((1 << 130) - 5)
    return nonce + locked + ((total + int.from_bytes(aes(tag, nonce), 'little')) % (1 << 128)).to_bytes(16, 'little')


def main(restic, repository, name):
    password = os.environ['RESTIC_PASSWORD'].encode()
    printed = subprocess.run([restic, '--repo', repository, '--no-lock', '--no-cache', 'cat', 'masterkey'], check=True, stdout=subprocess.PIPE).stdout
    keys = os.path.join(repository, 'keys')
    with open(os.path.join(keys, name), 'rb') as file:
        key = json.load(file)
    salt = os.urandom(64)
    locked = seal(scrypt(password, salt, COST, 64), json.dumps(json.loads(printed)).encode())
    key.update(N=COST, r=1, p=1, salt=base64.b64encode(salt).decode(), data=base64.b64encode(locked).decode())
    text = json.dumps(key).encode()
    # restic 拿内容的 SHA256 当文件名，读的时候核对。先放好新的再删旧的
    with open(os.path.join(keys, hashlib.sha256(text).hexdigest()), 'wb') as file:
        file.write(text)
    os.remove(os.path.join(keys, name))


if __name__ == '__main__':
    main(*sys.argv[1:4])

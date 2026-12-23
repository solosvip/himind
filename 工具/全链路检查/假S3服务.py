# 备份检查用的假对象存储（第 1 段第 28 张工单）：照 S3 的样子收发对象，restic 把它当阿里云 OSS、腾讯云 COS 那样的对象存储用；
# 东西放在给的文件夹里（restic 加过密的），检查不碰真的云。后台的小测试（app/Tests/AgentTests/BackupRemoteTests.swift）和全链路都用它。
# 用法：python3 假S3服务.py <端口> <存放文件夹> [记录文件]
#   端口写 0 就挑一个空着的；开始听以后先在第一行印出听的是哪个端口（检查读它）。
#   只认一对钥匙：AccessKey ID「e2e-key-id」、Secret「e2e-secret」；每个请求照 AWS 签名第 4 版核对：
#   ID 不对回 InvalidAccessKeyId，Secret 不对（签名对不上）回 SignatureDoesNotMatch，和真的一样——检查看 himind 能不能说清是哪一项填错了。
#   只有一个存储桶「himind-e2e」，别的桶回 NoSuchBucket。
#   restic 用到的都有：看桶在不在、在哪个地域，按前缀列对象（ListObjectsV2），对象的 HEAD、GET（可以只要一段）、PUT、DELETE。
#   上传用的分块签名（aws-chunked）照拆开存；分块各自的签名不核对（整个请求的签名核对过了）。
#   给了记录文件就每个请求记一行：方法、路径、回了多少。
import hashlib
import hmac
import os
import sys
import urllib.parse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from xml.sax.saxutils import escape

KEY_ID, SECRET, BUCKET = "e2e-key-id", "e2e-secret", "himind-e2e"
port, root = int(sys.argv[1]), os.path.abspath(sys.argv[2])
log = sys.argv[3] if len(sys.argv) > 3 else None
os.makedirs(root, exist_ok=True)
NS = "http://s3.amazonaws.com/doc/2006-03-01/"


def quote(text):
    return urllib.parse.quote(text, safe="-_.~")


def hmac256(key, message):
    return hmac.new(key, message.encode(), hashlib.sha256).digest()


def unchunk(raw):
    """aws-chunked：「十六进制长度;chunk-signature=…\\r\\n 数据 \\r\\n」一段段接着，长度 0 的那段收尾"""
    out, at = bytearray(), 0
    while True:
        end = raw.index(b"\r\n", at)
        size = int(raw[at:end].split(b";")[0], 16)
        at = end + 2
        if size == 0:
            return bytes(out)
        out += raw[at:at + size]
        at += size + 2


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def send(self, status, body=b"", kind="application/xml", headers=None):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)
        if log:
            with open(log, "a", encoding="utf-8") as out:
                out.write(f"{self.command} {self.path} {status}\n")

    def fail(self, status, code, message):
        body = (f'<?xml version="1.0" encoding="UTF-8"?><Error><Code>{code}</Code><Message>{escape(message)}</Message>'
                f"<Resource>{escape(self.path)}</Resource><RequestId>e2e</RequestId></Error>").encode()
        self.send(status, body)

    def authorized(self):
        """照签名第 4 版重算一遍：对上了回 None，对不上回（状态、代码、原话）"""
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("AWS4-HMAC-SHA256 "):
            return 403, "AccessDenied", "Anonymous access is forbidden for this operation."
        fields = dict(part.strip().split("=", 1) for part in auth[len("AWS4-HMAC-SHA256 "):].split(","))
        scope = fields["Credential"].split("/")
        if scope[0] != KEY_ID:
            return 403, "InvalidAccessKeyId", "The Access Key Id you provided does not exist in our records."
        signed = fields["SignedHeaders"].split(";")
        url = urllib.parse.urlsplit(self.path)
        pairs = sorted(urllib.parse.parse_qsl(url.query, keep_blank_values=True))
        query = "&".join(f"{quote(name)}={quote(value)}" for name, value in pairs)
        headers = "".join(f"{name}:{' '.join((self.headers.get(name) or '').split())}\n" for name in signed)
        canonical = "\n".join([self.command, url.path, query, headers, ";".join(signed), self.headers.get("x-amz-content-sha256", "")])
        to_sign = "\n".join(["AWS4-HMAC-SHA256", self.headers.get("x-amz-date", ""), "/".join(scope[1:]), hashlib.sha256(canonical.encode()).hexdigest()])
        key = ("AWS4" + SECRET).encode()
        for part in scope[1:]:
            key = hmac256(key, part)
        if not hmac.compare_digest(hmac.new(key, to_sign.encode(), hashlib.sha256).hexdigest(), fields.get("Signature", "")):
            return 403, "SignatureDoesNotMatch", "The request signature we calculated does not match the signature you provided. Check your key and signing method."
        return None

    def handle_any(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        refused = self.authorized()
        if refused:
            return self.fail(*refused)
        url = urllib.parse.urlsplit(self.path)
        bucket, _, key = urllib.parse.unquote(url.path).lstrip("/").partition("/")
        if bucket != BUCKET:
            return self.fail(404, "NoSuchBucket", "The specified bucket does not exist")
        query = dict(urllib.parse.parse_qsl(url.query, keep_blank_values=True))
        if not key:
            return self.bucket(query)
        if ".." in key.split("/"):
            return self.fail(400, "InvalidArgument", "bad key")
        path = os.path.join(root, key)
        if self.command == "PUT":
            data = unchunk(raw) if self.headers.get("x-amz-content-sha256", "").startswith("STREAMING-") else raw
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path + ".写到一半", "wb") as out:
                out.write(data)
            os.replace(path + ".写到一半", path)
            return self.send(200, headers={"ETag": f'"{hashlib.md5(data).hexdigest()}"'})
        if self.command == "DELETE":
            if os.path.isfile(path):
                os.remove(path)
            return self.send(204)
        if not os.path.isfile(path):
            return self.fail(404, "NoSuchKey", "The specified key does not exist.")
        with open(path, "rb") as source:
            data = source.read()
        stamp = datetime.fromtimestamp(os.path.getmtime(path), timezone.utc)
        headers = {"ETag": f'"{hashlib.md5(data).hexdigest()}"', "Last-Modified": stamp.strftime("%a, %d %b %Y %H:%M:%S GMT"), "Accept-Ranges": "bytes"}
        wanted = self.headers.get("Range", "")
        if self.command == "GET" and wanted.startswith("bytes="):
            first, _, last = wanted[len("bytes="):].partition("-")
            start, end = int(first or 0), min(int(last) if last else len(data) - 1, len(data) - 1)
            headers["Content-Range"] = f"bytes {start}-{end}/{len(data)}"
            return self.send(206, data[start:end + 1], "application/octet-stream", headers)
        if self.command == "HEAD":
            self.send_response(200)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Content-Type", "application/octet-stream")
            for name, value in headers.items():
                self.send_header(name, value)
            self.end_headers()
            return
        return self.send(200, data, "application/octet-stream", headers)

    def bucket(self, query):
        if self.command == "HEAD" or (self.command == "PUT" and not query):
            return self.send(200)
        if "location" in query:
            return self.send(200, f'<?xml version="1.0" encoding="UTF-8"?><LocationConstraint xmlns="{NS}">us-east-1</LocationConstraint>'.encode())
        if self.command != "GET":
            return self.fail(405, "MethodNotAllowed", "The specified method is not allowed against this resource.")
        prefix, delimiter = query.get("prefix", ""), query.get("delimiter", "")
        after = query.get("continuation-token") or query.get("start-after") or query.get("marker") or ""
        limit = int(query.get("max-keys") or 1000)
        keys = []
        for folder, _, files in os.walk(root):
            for name in files:
                if not name.endswith(".写到一半"):
                    keys.append(os.path.relpath(os.path.join(folder, name), root).replace(os.sep, "/"))
        contents, prefixes = [], []
        for key in sorted(keys):
            if not key.startswith(prefix) or key <= after:
                continue
            rest = key[len(prefix):]
            if delimiter and delimiter in rest:
                common = prefix + rest.split(delimiter)[0] + delimiter
                if common not in prefixes:
                    prefixes.append(common)
                continue
            contents.append(key)
        listed = (contents + prefixes)[:limit]
        truncated = len(contents) + len(prefixes) > limit
        rows = []
        for key in contents:
            if key not in listed:
                continue
            path = os.path.join(root, key)
            stamp = datetime.fromtimestamp(os.path.getmtime(path), timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
            rows.append(f"<Contents><Key>{escape(key)}</Key><LastModified>{stamp}</LastModified><ETag>&quot;e2e&quot;</ETag>"
                        f"<Size>{os.path.getsize(path)}</Size><StorageClass>STANDARD</StorageClass></Contents>")
        rows += [f"<CommonPrefixes><Prefix>{escape(common)}</Prefix></CommonPrefixes>" for common in prefixes if common in listed]
        token = f"<NextContinuationToken>{escape(listed[-1])}</NextContinuationToken><NextMarker>{escape(listed[-1])}</NextMarker>" if truncated else ""
        body = (f'<?xml version="1.0" encoding="UTF-8"?><ListBucketResult xmlns="{NS}"><Name>{BUCKET}</Name><Prefix>{escape(prefix)}</Prefix>'
                f"<KeyCount>{len(listed)}</KeyCount><MaxKeys>{limit}</MaxKeys><IsTruncated>{str(truncated).lower()}</IsTruncated>{token}{''.join(rows)}</ListBucketResult>")
        return self.send(200, body.encode())

    do_GET = do_PUT = do_HEAD = do_DELETE = do_POST = handle_any


server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
print(server.server_address[1], flush=True)
server.serve_forever()

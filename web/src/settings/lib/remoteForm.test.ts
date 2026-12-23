// 添加服务器、对象存储的窗口：还差什么、换服务商时地域跟着换、钥匙的叫法（第 1 段第 28 张工单）。
import { describe, expect, test } from 'vitest';
import type { BucketFields, ServerFields } from '../../bridge';
import { blank, keyNames, missing, regionsOf, withProvider } from './remoteForm';

describe('服务器、对象存储的表', () => {
  test('空白的表：端口 22、文件夹 himind、用 SSH 钥匙登录；对象存储先选阿里云杭州', () => {
    expect(blank('sftp')).toMatchObject({ port: '22', folder: 'himind', login: 'key' });
    expect(blank('s3')).toMatchObject({ provider: 'aliyun', region: 'cn-hangzhou', folder: 'himind' });
  });

  test('还差什么：照表上从上往下第一个没填的说（防：按钮点不了又不知道为什么）', () => {
    const server = blank('sftp') as ServerFields;
    expect(missing(server)?.field).toBe('host');
    expect(missing({ ...server, host: 'nas.local' })?.field).toBe('user');
    expect(missing({ ...server, host: 'nas.local', port: '七', user: 'a' })?.field).toBe('port');
    expect(missing({ ...server, host: 'nas.local', port: '', user: 'a' })).toBeNull();
    expect(missing({ ...server, host: 'nas.local', user: 'a', login: 'password' })).toEqual({ field: 'password', message: '请填写登录服务器的密码' });
    const bucket = blank('s3') as BucketFields;
    expect(missing(bucket)?.field).toBe('bucket');
    expect(missing({ ...bucket, bucket: 'b' })?.message).toBe('请填写 AccessKey ID');
    expect(missing({ ...withProvider(bucket, 'tencent'), bucket: 'b', key_id: 'id' })?.message, '腾讯云照它自己的叫法').toBe('请填写 SecretKey');
    expect(missing(withProvider(bucket, 'other'))?.field).toBe('endpoint');
    expect(missing({ ...bucket, bucket: 'b', key_id: 'id', secret: 's' })).toBeNull();
  });

  test('换服务商：地域换成那一家的第一个，别的家留空让人填；填过的别的照旧', () => {
    const bucket = { ...(blank('s3') as BucketFields), bucket: 'b', key_id: 'id' };
    expect(withProvider(bucket, 'tencent')).toMatchObject({ provider: 'tencent', region: regionsOf('tencent')[0]!.value, bucket: 'b', key_id: 'id' });
    expect(withProvider(bucket, 'other').region).toBe('');
    expect(keyNames('tencent')).toEqual({ id: 'SecretId', secret: 'SecretKey' });
    expect(keyNames('other')).toEqual({ id: 'AccessKey ID', secret: 'AccessKey Secret' });
  });
});

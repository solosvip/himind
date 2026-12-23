// 添加服务器、对象存储的窗口要的几样（第 1 段第 28 张工单，DestinationSheet 用）：空白的表、各家的地域、各家对那一对钥匙的叫法、还差哪一项没填。
// 只算数，不碰页面，好单独测。后台另外再核对一遍（app/Sources/Agent/Backup/BackupRemote.swift），这里只拦明摆着没填的，不猜格式。
import { REMOTE_FOLDER, type BucketFields, type RemoteFields, type ServerFields } from '../../bridge';

export type RemoteKind = RemoteFields['kind'];
export type Provider = BucketFields['provider'];
type Region = { value: string; label: string };

/** 阿里云 OSS 常用的地域（控制台上「地域」那一栏的写法；编号是 OSS 地址里 oss- 后面那一段） */
export const ALIYUN_REGIONS: readonly Region[] = [
  { value: 'cn-hangzhou', label: '华东1（杭州）' },
  { value: 'cn-shanghai', label: '华东2（上海）' },
  { value: 'cn-qingdao', label: '华北1（青岛）' },
  { value: 'cn-beijing', label: '华北2（北京）' },
  { value: 'cn-zhangjiakou', label: '华北3（张家口）' },
  { value: 'cn-huhehaote', label: '华北5（呼和浩特）' },
  { value: 'cn-wulanchabu', label: '华北6（乌兰察布）' },
  { value: 'cn-shenzhen', label: '华南1（深圳）' },
  { value: 'cn-heyuan', label: '华南2（河源）' },
  { value: 'cn-guangzhou', label: '华南3（广州）' },
  { value: 'cn-chengdu', label: '西南1（成都）' },
  { value: 'cn-hongkong', label: '中国香港' },
  { value: 'ap-southeast-1', label: '新加坡' },
  { value: 'ap-northeast-1', label: '日本（东京）' },
  { value: 'us-west-1', label: '美国（硅谷）' },
  { value: 'us-east-1', label: '美国（弗吉尼亚）' },
];

/** 腾讯云 COS 常用的地域 */
export const TENCENT_REGIONS: readonly Region[] = [
  { value: 'ap-beijing', label: '北京' },
  { value: 'ap-nanjing', label: '南京' },
  { value: 'ap-shanghai', label: '上海' },
  { value: 'ap-guangzhou', label: '广州' },
  { value: 'ap-chengdu', label: '成都' },
  { value: 'ap-chongqing', label: '重庆' },
  { value: 'ap-hongkong', label: '中国香港' },
  { value: 'ap-singapore', label: '新加坡' },
  { value: 'ap-tokyo', label: '东京' },
  { value: 'na-siliconvalley', label: '硅谷' },
  { value: 'na-ashburn', label: '弗吉尼亚' },
];

export const PROVIDERS: readonly { value: Provider; label: string }[] = [
  { value: 'aliyun', label: '阿里云 OSS' },
  { value: 'tencent', label: '腾讯云 COS' },
  { value: 'other', label: '其他兼容 S3 的服务' },
];

/** 这一家有哪些地域可选（别的家自己填，是空的） */
export const regionsOf = (provider: Provider): readonly Region[] =>
  provider === 'aliyun' ? ALIYUN_REGIONS : provider === 'tencent' ? TENCENT_REGIONS : [];

/** 那一对钥匙各家怎么叫（和后台 BackupRemote.names 一样）：腾讯云叫 SecretId、SecretKey */
export const keyNames = (provider: Provider) =>
  provider === 'tencent' ? { id: 'SecretId', secret: 'SecretKey' } : { id: 'AccessKey ID', secret: 'AccessKey Secret' };

export function blank(kind: RemoteKind): RemoteFields {
  if (kind === 'sftp') return { kind, name: '', host: '', port: '22', user: '', login: 'key', password: '', folder: REMOTE_FOLDER };
  return { kind, name: '', provider: 'aliyun', region: ALIYUN_REGIONS[0]!.value, endpoint: '', bucket: '', folder: REMOTE_FOLDER, key_id: '', secret: '' };
}

/** 换了一家：地域换成那一家的第一个（别的家清空，让用户自己填），别的照旧 */
export function withProvider(fields: BucketFields, provider: Provider): BucketFields {
  return { ...fields, provider, region: regionsOf(provider)[0]?.value ?? '' };
}

/** 还差哪一项没填（照表上从上往下的顺序，第一个）；都填了是 null */
export function missing(fields: RemoteFields): { field: string; message: string } | null {
  const empty = (value: string) => value.trim() === '';
  if (fields.kind === 'sftp') return serverMissing(fields);
  const names = keyNames(fields.provider);
  if (fields.provider === 'other' && empty(fields.endpoint)) return { field: 'endpoint', message: '请填写服务商提供的地址（Endpoint）' };
  if (empty(fields.bucket)) return { field: 'bucket', message: '请填写存储桶名称' };
  if (empty(fields.key_id)) return { field: 'key_id', message: `请填写 ${names.id}` };
  if (empty(fields.secret)) return { field: 'secret', message: `请填写 ${names.secret}` };
  return null;
}

function serverMissing(fields: ServerFields): { field: string; message: string } | null {
  if (fields.host.trim() === '') return { field: 'host', message: '请填写服务器地址' };
  const port = fields.port.trim();
  if (port !== '' && !(/^\d+$/.test(port) && Number(port) >= 1 && Number(port) <= 65535)) return { field: 'port', message: '端口应为 1 到 65535 之间的数字，通常为 22' };
  if (fields.user.trim() === '') return { field: 'user', message: '请填写登录服务器的用户名' };
  if (fields.login === 'password' && fields.password === '') return { field: 'password', message: '请填写登录服务器的密码' };
  return null;
}

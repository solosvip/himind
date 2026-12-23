// 服务器或 NAS（SFTP）、对象存储要填的那几项（第 1 段第 28 张工单）：添加备份的地方（DestinationSheet）和从备份还原（RestoreSheet，第 30 张）共用。
// 每种只摆它要的几项；填错的那一项（wrong，后台说的）框标红。在框里按 ↩ 交给 onEnter。名字只有添加时要（还原时用恢复出来的那个名字）。
import type { KeyboardEvent, ReactNode } from 'react';
import type { BucketFields, RemoteFields, ServerFields } from '../../bridge';
import { Segmented, Select, TextInput } from '../../parts';
import { keyNames, PROVIDERS, regionsOf, withProvider } from './remoteForm';

export function RemoteFieldsForm({ fields, wrong, withName, onChange, onEnter }: {
  fields: RemoteFields;
  wrong: string | null;
  withName: boolean;
  onChange(next: RemoteFields): void;
  onEnter(event: KeyboardEvent): void;
}) {
  const text = (label: string, name: string, value: string, set: (value: string) => void, placeholder: string, options: { password?: boolean; numeric?: boolean } = {}) => (
    <label className="set-form-row" data-field={name} data-invalid={wrong === name || undefined}>
      <span>{label}</span>
      <TextInput
        type={options.password ? 'password' : 'text'}
        inputMode={options.numeric ? 'numeric' : undefined}
        value={value}
        placeholder={placeholder}
        autoComplete={options.password ? 'new-password' : 'off'}
        spellCheck={false}
        invalid={wrong === name}
        onChange={(event) => set(event.currentTarget.value)}
        onKeyDown={onEnter}
      />
    </label>
  );
  const choice = (label: string, name: string, control: ReactNode) => (
    <div className="set-form-row" data-field={name} data-invalid={wrong === name || undefined}>
      <span>{label}</span>
      {control}
    </div>
  );
  const server = fields.kind === 'sftp' ? fields : null;
  const bucket = fields.kind === 's3' ? fields : null;
  const setServer = (patch: Partial<ServerFields>) => server && onChange({ ...server, ...patch });
  const setBucket = (patch: Partial<BucketFields>) => bucket && onChange({ ...bucket, ...patch });
  const names = bucket ? keyNames(bucket.provider) : null;
  const regions = bucket ? regionsOf(bucket.provider) : [];
  return (
    <>
      {server && (
        <>
          {text('地址', 'host', server.host, (host) => setServer({ host }), 'nas.local 或 192.168.1.10')}
          {text('端口', 'port', server.port, (port) => setServer({ port }), '22', { numeric: true })}
          {text('用户名', 'user', server.user, (user) => setServer({ user }), '用于登录服务器')}
          {choice(
            '登录方式',
            'login',
            <Segmented
              surface="block"
              label="登录方式"
              value={server.login}
              options={[
                { value: 'key', label: '本机的 SSH 密钥' },
                { value: 'password', label: '密码' },
              ]}
              onChange={(login) => setServer({ login })}
            />,
          )}
          {server.login === 'password' && text('密码', 'password', server.password, (password) => setServer({ password }), '储存在本机钥匙串中', { password: true })}
          {text('文件夹', 'folder', server.folder, (folder) => setServer({ folder }), '相对于登录后的个人目录；以 / 开头表示完整路径')}
          {withName && text('名称', 'name', server.name, (name) => setServer({ name }), '留空则使用服务器地址')}
        </>
      )}
      {bucket && names && (
        <>
          {choice(
            '服务商',
            'provider',
            <Select label="服务商" value={bucket.provider} options={PROVIDERS} onChange={(provider) => onChange(withProvider(bucket, provider))} />,
          )}
          {bucket.provider === 'other' ? text('地址', 'endpoint', bucket.endpoint, (endpoint) => setBucket({ endpoint }), '服务商提供的 Endpoint，例如 https://s3.example.com') : null}
          {regions.length
            ? choice('地域', 'region', <Select label="地域" value={bucket.region} options={regions} onChange={(region) => setBucket({ region })} />)
            : text('地域', 'region', bucket.region, (region) => setBucket({ region }), '服务商未要求时可留空')}
          {text('存储桶', 'bucket', bucket.bucket, (name) => setBucket({ bucket: name }), bucket.provider === 'tencent' ? '名称-APPID，例如 backup-1250000000' : '存储桶名称')}
          {text('文件夹', 'folder', bucket.folder, (folder) => setBucket({ folder }), '存储桶中的文件夹')}
          {text(names.id, 'key_id', bucket.key_id, (key_id) => setBucket({ key_id }), '在服务商控制台中创建')}
          {text(names.secret, 'secret', bucket.secret, (secret) => setBucket({ secret }), '储存在本机钥匙串中', { password: true })}
          {withName &&
            text('名称', 'name', bucket.name, (name) => setBucket({ name }), bucket.provider === 'other' ? '留空则使用地址中的域名' : `留空则使用「${PROVIDERS.find((one) => one.value === bucket.provider)!.label}」`)}
        </>
      )}
    </>
  );
}

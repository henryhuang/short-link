# ShortLink

基于 Node.js、SQLite、React 和 Ant Design 的短地址管理平台。

## 功能

- 管理员用户名密码登录，账号配置在环境变量中
- 登录 Session 持久化保存在 SQLite 中
- Mapping 创建、编辑、删除、搜索、筛选和分页
- Mapping 启用/停用、短地址复制
- 短地址跳转与访问次数统计
- SQLite 数据库文件路径可配置
- 桌面与移动端响应式管理界面

## 启动

```bash
cp .env.example .env
npm install
npm run dev
```

开发环境：

- 管理界面：<http://localhost:5173>
- API 与短地址服务：<http://localhost:9000>

请在 `.env` 中修改 `ADMIN_USERNAME`、`ADMIN_PASSWORD` 和 `SESSION_SECRET`。

## 生产运行

```bash
npm install
npm run build
NODE_ENV=production npm start
```

生产环境由 Express 在 `PORT` 端口同时提供管理界面、API 和短地址跳转。

## 生产部署

使用 Node.js 22、systemd 和 Nginx。服务只监听 127.0.0.1:9000。
main 推送或在 main 手动运行 GitHub Actions 时，CI 测试、构建并上传 dist、server、
依赖清单和安装脚本。部署不覆盖生产配置和数据库。不要重新运行历史版本的部署任务。

- GitHub Secrets 使用 REMOTE_HOST、REMOTE_USER（当前脚本需要 root）、SSH_PRIVATE_KEY、
  SSH_KNOWN_HOSTS（主机别名 short-link-production）和可选的 REMOTE_PORT（默认 22）。
- /opt/short-link/runtime 存放独立 Node 22 安装，包括 bin、lib 和 include。
  short-link-build 用户使用 Python 3、make 和 g++ 编译 better-sqlite3。
  发布时依赖清单、锁文件及 Node ABI 不变则复制上一版本的生产依赖。
- /opt/short-link/current 指向 releases 下的活动版本，保留最近五版。
  若重启或 /api/health 检查失败，自动尝试恢复上一版本。数据不会随版本回滚。
- systemd 先读取 /app/short-link/.env，再读取 /etc/default/short-link。
  后者按 deploy/short-link.defaults 设置端口、数据库路径和日志模式。
  保持原 SESSION_SECRET、管理员配置和域名。生产启动要求已有非空数据库。
- 服务使用 short-link 账号，可写 /app/short-link/data。服务和定时器模板在 deploy/，
  安装到 /etc/systemd/system。修改模板后执行 systemctl daemon-reload 并重启对应服务。
  这些宿主机文件与 /opt/short-link/backup.sh 不随应用发布更新。

```bash
sudo systemctl status short-link
sudo journalctl -u short-link -n 50 --no-pager
curl -fsS http://127.0.0.1:9000/api/health
```

## SQLite 每日备份

short-link-backup.timer 在北京时间每天 03:00 运行，停机错过时开机补跑。
short-link-backup.service 以 root 执行 /opt/short-link/backup.sh，使用 sqlite3 在线备份，
检查完整性及 mappings 和 sessions 表后，原子替换当日快照。只有成功时才清理旧文件。
/var/backups/short-link/short-link-YYYY-MM-DD.db 保留当天及前 29 个自然日。
同日手动执行会刷新当天快照。备份包含会话和目标地址，仅 root 可读，建议另做异地备份。

```bash
sudo systemctl enable --now short-link-backup.timer
sudo systemctl list-timers short-link-backup.timer
sudo systemctl start short-link-backup.service
sudo journalctl -u short-link-backup.service -n 20 --no-pager
```

恢复前先对选定快照执行 sqlite3 -readonly 的 PRAGMA integrity_check 并核对记录数。
停止 short-link 和备份定时器，确认备份任务已结束。另存当前数据库及日志文件后再恢复，
不要混用其他版本的 -wal、-shm 或 -journal 文件。恢复的数据库属主应为 short-link，
权限 0600。重新启动应用和定时器并核对统计。访问真实短链会增加访问计数。

### Nginx HTTPS 反向代理

项目提供了域名 `l.cnhalo.com` 的配置：

```text
deploy/nginx/l.cnhalo.com.conf
```

安装到宿主机 Nginx：

```bash
sudo cp deploy/nginx/l.cnhalo.com.conf \
  /etc/nginx/conf.d/l.cnhalo.com.conf
sudo nginx -t
sudo systemctl reload nginx
```

配置包含 HTTP 到 HTTPS 跳转和 HTTPS 反向代理。默认证书路径为：

```text
/etc/letsencrypt/live/l.cnhalo.com/fullchain.pem
/etc/letsencrypt/live/l.cnhalo.com/privkey.pem
```

如果证书位于其他目录，请修改配置。将 `l.cnhalo.com` 的 DNS A/AAAA
记录指向服务器，并在 `/app/short-link/.env` 中配置：

```dotenv
SESSION_COOKIE_SECURE=true
PUBLIC_BASE_URL=https://l.cnhalo.com
```

应用端口仅绑定到 `127.0.0.1:9000`，外部请求统一通过 Nginx 的 80
和 443 端口访问。

访问行为：

- `https://l.cnhalo.com/` 跳转到 `https://cnhalo.com`
- `https://l.cnhalo.com/admin` 打开管理后台
- `https://l.cnhalo.com/r/{code}` 执行短链跳转

## 环境变量

| 名称 | 说明 | 默认值 |
| --- | --- | --- |
| `PORT` | 服务端口 | `9000` |
| `DB_PATH` | SQLite 数据库文件地址 | `/app/short-link/data/short-link.db` |
| `SQLITE_JOURNAL_MODE` | SQLite journal 模式，可设为 `WAL`；默认 `DELETE` 避免部署挂载目录需要 `-shm` 文件 | `DELETE` |
| `ADMIN_USERNAME` | 管理员用户名 | 必填 |
| `ADMIN_PASSWORD` | 管理员密码 | 必填 |
| `SESSION_SECRET` | Session 签名密钥 | 必填 |
| `SESSION_COOKIE_SECURE` | 是否仅通过 HTTPS 发送 Session Cookie | HTTPS 部署为 `true` |
| `PUBLIC_BASE_URL` | 生成短地址时使用的公开服务地址 | `http://localhost:$PORT` |

默认 `SQLITE_JOURNAL_MODE=DELETE` 时，应用启动前会将同名
`*.db-wal` / `*.db-shm` 文件备份为 `.bak-*`，避免已有 WAL 辅助文件导致
挂载目录上的 SQLite shared-memory resize 错误。

## 测试

```bash
npm test
```

## 酥酥故事短链接口

POST /api/integrations/susu/stories 仅接受 `{"storyId":"故事的 CUID"}`。
使用独立的 32 字节随机令牌（小写十六进制），在 Authorization 请求头使用 Bearer。
服务端 SUSU_TOKEN_SHA256 保存令牌文本的 SHA-256 小写十六进制摘要。未配置时关闭接口。
目标固定为时光机的 /stories/{id}。新建返回 201，重复请求返回 200 和相同的 shortUrl。
停用或冲突返回 409。此令牌无管理权限。更换摘要后重启服务即可撤销旧令牌。

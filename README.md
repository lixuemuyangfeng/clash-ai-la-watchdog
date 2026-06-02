# Clash AI LA Watchdog

Clash Verge Rev 的本地看门狗，用来稳定维护这套路由：

- OpenAI / ChatGPT / Anthropic / Claude 相关域名走洛杉矶节点组。
- 其他海外站点走自动测速代理组。
- 国内站点继续按 Clash 规则直连。
- 订阅刷新、配置被覆盖、电脑重启后自动恢复。

## 工作机制

Clash Verge Rev 的远程订阅文件会在更新订阅时被重新下载，所以直接修改订阅生成的 YAML 很容易被覆盖。这个项目用两层机制解决：

1. **脚本覆写**

   看门狗会维护 Clash Verge 当前订阅挂载的脚本覆写文件。订阅加载完成后，脚本会把代理组重写为：

   ```text
   AI-洛杉矶
   海外自动选择
   ```

   并把 OpenAI / Anthropic 相关域名规则放在规则列表最前面。

2. **macOS LaunchAgent 看门狗**

   安装后会创建用户级 LaunchAgent：

   ```text
   ~/Library/LaunchAgents/com.codex.clash-ai-la-watchdog.plist
   ```

   它会在登录时运行，并每 10 秒检查一次 Clash Verge 配置。

## 快速判断

看门狗不会每 10 秒重写配置。它会先读取状态指纹，指纹包括：

- `profiles.yaml` 的更新时间和大小
- 当前订阅文件名
- 当前订阅 YAML 的更新时间和大小
- `clash-verge.yaml` 的更新时间和大小
- 脚本覆写文件名、更新时间和大小

如果这些没有变化，脚本会静默退出。订阅更新导致文件变化后，下一个 10 秒周期会做完整检查和修复。

## 规则结果

看门狗会确保当前配置包含：

```yaml
proxy-groups:
  - name: AI-洛杉矶
    type: url-test
    proxies:
      - 所有名称匹配洛杉矶/LA/Los Angeles/California 的节点
  - name: 海外自动选择
    type: url-test
    proxies:
      - 所有代理节点
```

并插入这些优先规则：

```text
DOMAIN-SUFFIX,openai.com,AI-洛杉矶
DOMAIN-SUFFIX,chatgpt.com,AI-洛杉矶
DOMAIN-SUFFIX,oaistatic.com,AI-洛杉矶
DOMAIN-SUFFIX,oaiusercontent.com,AI-洛杉矶
DOMAIN-SUFFIX,anthropic.com,AI-洛杉矶
DOMAIN-SUFFIX,claude.ai,AI-洛杉矶
```

海外规则集会被改到 `海外自动选择`，国内 `DIRECT` / `GEOIP,CN` / `cncidr` 规则保持直连。

## 安装

```bash
./scripts/install.sh
```

安装脚本会：

- 复制看门狗到 Clash Verge 的 Application Support 目录
- 写入 LaunchAgent
- 加载 LaunchAgent
- 立即强制检查一次

## 卸载

```bash
./scripts/uninstall.sh
```

卸载脚本会停止并移除 LaunchAgent，但不会删除 Clash Verge 里的备份文件。

## 手动检查

```bash
ruby "$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/codex-watchdog/clash_ai_la_watchdog.rb" --force
```

## 日志

```text
~/Library/Logs/com.codex.clash-ai-la-watchdog.log
~/Library/Logs/com.codex.clash-ai-la-watchdog.stdout.log
~/Library/Logs/com.codex.clash-ai-la-watchdog.stderr.log
```

正常快速退出不会写日志。只有强制检查、修复、错误时才写。

## 备份

每次修改 Clash Verge 配置前，看门狗会在原目录生成备份：

```text
*.watchdog-bak-YYYYMMDDHHMMSS
```


# 智伴 1X（GS705B）小智纯对话版（sair 4.2.6）· 部署包

> 仅用于用户自有的智伴 1X（GS705B）。这是**用户态 `/var/upgrade` 部署包**，不是整机线刷固件镜像；不改只读 rootfs、`launcher`、`manager`、NAND 原始分区或 bootloader。

> **版本更新说明**：当前 `main` 自 2026-12-21 起为 **`sair 4.2.6` + `xwebd 1.6.3-loopback` 小智纯对话版**。旧的 `sair 4.1.5` 极简初始包只保留在 Git 历史 commit `5481285`，**请勿按旧版使用**。

本仓库现在发布的是用户当前小智核心版本 **`sair 4.2.6` + 仅回环监听的 `xwebd 1.6.3-loopback`** 的纯对话裁剪包，加无 telnet 的最小开机钩子；它不是旧的 4.1.5 初始基线。只保留小智对话，不包含校园网、网络播放器/点歌台/电脑投送、`sair_agent`、DSH/AI 副屏或第三方插件。

`sair 4.2.6` 二进制本身包含音乐播放相关代码路径，但本包不部署 `music-web`、`sair_agent`、Navidrome/网络播放器、校园网或 AI 面板，也不提供、不配置任何额外服务。如 4.2.6 运行时在 `/var/upgrade` 产生 `.mem_probe.log` / `.mem_phase.log`，那是上游自带的诊断日志（回滚清单已包含删除它们）。

> **给正在换电脑/新账号的朋友**：完整零基础上手步骤见 [`docs/WINDOWS_SETUP.md`](docs/WINDOWS_SETUP.md)。**不需要、也不包含任何旧设备已绑定的账号、激活码、`ws_token` 或旧配置**；部署完成后请用**你自己的 `xiaozhi.me` 账号**激活并关闭 OTA，详见该文档第 7 节。

> **为什么 xwebd 用 1.6.3-loopback 而不是 1.6.0**：1.6.0 对局域网监听 `0.0.0.0:8080` 且无认证；回环版从 1.6.3 源码只改监听地址为 `127.0.0.1`（其余逻辑不变），保留小智激活/状态/控制能力，避免家里同网段设备访问无认证管理口。`sair 4.2.6 + xwebd 1.6.3-loopback` 是历史设备上实际运行过的小智核心组合（旧设备上另外叠加的校园网/播放器/agent/AI 副屏已全部剔除，不在本包内）；即便如此，每台新设备仍必须按 G0–G3 逐项实机验收，失败时按回滚/降级处理。

## 包含内容

| 文件 | 目标位置 | 大小 (B) | MD5 | SHA-256 | 说明 |
|---|---|---:|---|---|---|
| `sair` | `/var/upgrade/sair` | 977,640 | `3b0304f426c52eaace2b83277c1b2465` | `483b393967d705bdb3c7ba0e37d55618281f0ce484c6e619f6883f9a0a5ceed6` | 来自 `tojoevan/xiaozhi-zhiban-1x` main `a09991b` 的 4.2.6 预编译语音助手（MIT；基于 `moyu929/xiaozhi-zhiban`） |
| `xwebd` | `/var/upgrade/xwebd` | 133,820 | `a599d9ca1795a744fed93ee2fb73a6ad` | `7214a05f4655ee65d06053d113a26cc805caa380ead1d0ad8bc3045f80305e8b` | `1.6.3-loopback`：`deploy-staging\xwebd_loopback_163`（同 `work\xwebd_loopback\out\xwebd`），相对上游 1.6.3 仅监听地址改为 `127.0.0.1` |
| `boot_watchdog.sh` | `/var/upgrade/boot_watchdog.sh` | 4,446 | `a57e4fe9db48d017975cdedea8914bd6` | `b1f7e387d4f9f83f4cb5355f8808d137fed68402d8e9232c7fcc712bba4a022a` | 上游看门狗加固版：去掉紧急重置模板里的 telnet 行；LF-only |
| `test.sh` | `/var/upgrade/test.sh` | 247 | `38d72c80c6c18410b7c396a9c65b30bd` | `c72877a7c5ddb59688aaaa7997f1f5182aceb7237d23a07fdd46b99be3e57470` | 最小自启：仅拉起 `xwebd` 与 `boot_watchdog.sh`；无 telnet；LF-only |
| `use_limit_exhausted.mp3` | `/var/upgrade/use_limit_exhausted.mp3` | 23,976 | `77165111733e92598b6f5458f66642b3` | `5cd21358aa4ec802edd0b898f693573fd3825f7fc75f4336d86ff2139476361c` | sair 上游触限提示音，避免缺失时回退到原生占位音 |
| `xwebd_persist.conf` | `/var/upgrade/xwebd_persist.conf` | 9 | `e008b02961a2ae7b92d38f82606a2c6e` | `924d57ac4892c0ba4a8a92ce1b46a00aa1816e678d7ddec449796e2fdc903ec3` | 唯一内容 `telnet=0\n`，阻止 xwebd 恢复/开启 telnet；LF-only |

包内另含 `SHA256SUMS.txt`、`MANIFEST.txt`、本说明与可选的 `deploy.ps1` 助手；前三者中的后两者（校验/清单/说明/脚本）不是上机文件。`watchdog_guard.sh` 不包含（`test.sh` 与看门狗都不调用它，它是调试写共享内存的用途）。`download/` 无需手工创建，`rcS` 每次开机 `mkdir -p /var/upgrade/download`。

### 如果回环版必须降级

仅在 G3 中回环版本身失败（例如 `/api/version` 不是 `1.6.3-loopback`、启动异常）时，可单独将 `xwebd` 换回上游 1.6.0：文件 `deploy-staging\xwebd`，71,644 B，MD5 `203c60313c53684febe9fb4e8877b0cd`，SHA-256 `0298da4c95616a57775ab5c9871956c0e9bd145cebb3a9d7ea8dde50bf2ae028`；其余五个文件不动。**换回 1.6.0 后 8080 会监听 0.0.0.0 且无认证，只能作为受信家庭局域网内的临时方案，必须不接访客网、不做端口映射，并在报告中如实记录风险。**

## 明确不包含

- **校园网**：不含 `ipgw_boot.sh`、`IPGW-Meta`、CA bundle、`.ipgw/config.yaml`、任何校园凭据或认证保活。
- **网络播放器/音乐后台**：不含 `music-web`、Navidrome 配置、`sair_agent`、`sair_agent.conf`、`sair_agent.key`、agent watchdog、音频投送或音乐路由启动钩子。
- **AI 面板/DSH 副屏**：不含 `dsh_disp*`、`dsh-display-bridge`、`secondary-screen` renderer、帧服务、提醒中心。
- **其它**：不含 `watchdog_guard.sh`、插件、launcher-stub、第三方面板、原厂私有固件镜像、任何 token/日志/旧设备备份；不装 DUI 补丁、不改原厂库。

## 上机前硬门禁（全部通过才可部署）

以下命令在接有设备的 Windows 10/11 电脑执行；先设 `$adb` 为 platform-tools 的 `adb.exe` 路径（例如 `C:\platform-tools\adb.exe`，或 Android SDK 的 `C:\Users\<user>\AppData\Local\Android\Sdk\platform-tools\adb.exe`）。

### G0 设备可见与身份（只读）

```powershell
& $adb devices -l
& $adb shell "id; uname -a; cat /proc/version; cat /proc/device-tree/model 2>/dev/null; df -k /var/upgrade /tmp /; ls -lA /var/upgrade /etc/test.sh /etc/init.d; mount; free"
```

期望：
- 唯一在线 `device`（不是 `unauthorized`/`offline`/空）；`uid=0(root)`；内核 Linux 3.10.x / armv7l；型号为 GS705B 或设备树 `ats3605`。
- `/var/upgrade` 为 vfat（约 10,079 KB），当前可用空间建议 ≥3 MB（本包约 1.1 MB）；目标六个文件（`sair`、`xwebd`、`test.sh`、`boot_watchdog.sh`、`use_limit_exhausted.mp3`、`xwebd_persist.conf`）**均不存在**，即干净原厂基线；原厂 `rcS` 会创建 `/var/upgrade/download`，以设备实际 `ls` 为准。
- 若 `/var/upgrade` 已有自定义文件，先停下逐项核对并备份，不要覆盖；若 `adb devices` 为空，先检查数据线是否支持数据、换 USB 2.0 口/后置口、机器人是否开机完成；仍为空则不能部署。

### G1 原厂哈希与外备份（只读 + 外备）

```powershell
& $adb shell "md5sum /usr/bin/sair /usr/lib/libsair_asr.so /usr/local/resource/duilite/saveprofile.txt /etc/init.d/rcS /etc/test.sh /etc/init.d/test.sh /etc/user/def_config.bin /usr/bin/manager /usr/bin/launcher 2>/dev/null; ls -lA /var/upgrade; df -k /var/upgrade"
```

与已知的 GS705B 原厂基线核对，至少以下一致（任一不符就停，先确认该新机批次/固件并重新备份，不要硬刷）：
- `/usr/bin/sair` = `740576487f9306a1dc6aa3cdbc1a15e1`
- `/usr/lib/libsair_asr.so` = `3543714fd4a607be1e9e4db29830859e`
- `/etc/init.d/rcS` = `f08930ac2106d2339d7cf468317a04bc`
- `/etc/test.sh`（或 `/etc/init.d/test.sh`，实际存在者） = `c48467893dbc9e39ecc5268c75e1f702`（内容只是调用 `/var/upgrade/test.sh` 的只读包装）
- `/etc/user/def_config.bin` = `97cb5d7e9a71e13108cd19328ff47658`
- `/usr/local/resource/duilite/saveprofile.txt` = `ce17e9cc7ecd2cd72696f179e557d492`
- `/usr/bin/manager` = `42bdaf8635b7153de34356fb518ad30d`；`/usr/bin/launcher` = `53896a492dba21bf0e6471239eb78777`

**外备份（必须）**：把 `/var/upgrade` 全量（含隐藏文件；用 `adb exec-out tar -cf` 或 `adb pull`，并保留 `ls -laR` 与 md5 清单）以及上述 `/usr/bin/sair`、`/usr/lib/libsair_asr.so`、`saveprofile.txt`、`rcS`、`/etc/test.sh`、`def_config.bin`、`manager`、`launcher` 拉到 PC；在 PC 上计算 MD5/SHA-256 并读回校验。不要只存设备内，不要依赖 `sair_backup`（看门狗/卸载会删除它）。历史原厂备份参考 `backup/original-20261216/`。

### G2 Wi-Fi（硬门禁，先配网）

新设备必须先通过**原厂系统自己的设置界面**接入可用的 **2.4 GHz Wi-Fi**，确认已经拿到 IP 且外网可达（例如 `adb shell "ifconfig wlan0"` 有 `inet addr:...`；必要时从设备 ping 网关/外网）。原厂系统正常运行时 `wpa_supplicant` 已在跑，因此应可在原厂 UI 配网；若原厂界面无法配网，停下再定，不要盲目用 ADB 写 `wpa` 配置。

**为什么必须先连 Wi-Fi**：自定义 `sair 4.2.6` 在无 Wi-Fi 时可能阻塞到原厂软看门狗约 50 秒超时并整机重启，反复短命启动会触发 `boot_watchdog.sh` 紧急清理（删除 `sair`/`xwebd`/`sair_backup` 并重写 `test.sh`）。在改名为 `sair`/`test.sh` 并被重启之前，自定义 `sair` 不会生效；**Wi-Fi 未通过前不要执行最终改名和重启**。`deploy.ps1 -Mode Deploy` 会在上传前再次检查 `wlan0` 的 IP/carrier，不通过直接拒绝。

### G3 供电与稳定性

接稳定电源，电量建议 ≥50%；确认供电/电池状态（`cat /sys/class/power_supply/battery/capacity`、`status`、`atc260x-usb/online`、`atc260x-wall/online`）。部署后至少等 **150 秒**，不要短时间内连续手动重启。

## 部署

### 方式 A（推荐）：使用包内 `deploy.ps1` 助手（在接设备的 Windows 电脑上）

把整个包解压到纯英文目录（如 `C:\zhiban1x-xiaozhi-base`），在 Windows PowerShell 5.1 中执行（`-EvidenceDir` 指向外部证据目录）：

```powershell
Set-Location C:\temp\zhiban1x-xiaozhi-base
$adb = Join-Path $env:USERPROFILE 'AppData\Local\Android\Sdk\platform-tools\adb.exe'
$ev  = 'C:\temp\zhiban1x-evidence'
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Preflight -EvidenceDir $ev
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Backup    -EvidenceDir $ev
# 确认机器人已连 2.4GHz Wi-Fi 且有 IP 后：
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Deploy    -EvidenceDir $ev -Reboot
# 等约 150 秒后：
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Verify    -EvidenceDir $ev
```

脚本只做：Preflight（只读 + 哈希/空间/目标文件检查）→ Backup（拉取原厂文件与 `/var/upgrade` tar，校验后写 `BACKUP_OK.txt`）→ Deploy（核对本地 `SHA256SUMS.txt`、原厂哈希、Wi-Fi 与空间后才上传 `.zbase_new`、回读 MD5、改名并 `sync`；`test.sh` 最后改名；`-Reboot` 才重启）→ Verify（等 uptime ≥150s，查进程路径、`.boot_alive_marker`、`crash_count=0`、无被排除进程/telnet、8080 仅回环 `0100007F:1F90`、`/api/version=1.6.3-loopback`、Assistant 安全字段）。它不读取/输出 `ws_token`、激活码等原文；不触碰 rootfs/NAND 原分区。

把 `C:\temp\zhiban1x-evidence`（至少 `backup/BACKUP_OK.txt`、`preflight_summary.txt`、`DEPLOY_OK.txt`、`VERIFY_OK.txt` 与脱敏日志）拷回本工作区 `research/minimal_flash_20261220/` 作为证据；不要在公开处分享完整 `/var/upgrade` 备份（可能含激活缓存 `.ws_config`/`.client_id`）。

### 方式 B：手动 adb（仅在确认 G0-G3 全部通过时）

```powershell
$adb = 'C:\Users\<user>\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$pkg = 'C:\temp\zhiban1x-xiaozhi-base'

# 1) 确认唯一设备在线
& $adb devices -l

# 2) 推送为 .zbase_new（不覆盖正在运行的任何文件）
foreach ($f in 'sair','xwebd','boot_watchdog.sh','test.sh','use_limit_exhausted.mp3','xwebd_persist.conf') {
    & $adb push "$pkg\$f" "/var/upgrade/$f.zbase_new"
    if ($LASTEXITCODE -ne 0) { throw "push failed: $f" }
}

# 3) 核对远端 MD5 与 README 表格一致（任一不符就停，不要改名）
& $adb shell "cd /var/upgrade && md5sum sair.zbase_new xwebd.zbase_new boot_watchdog.sh.zbase_new test.sh.zbase_new use_limit_exhausted.mp3.zbase_new xwebd_persist.conf.zbase_new"

# 4) 可执行位 + sync
& $adb shell "chmod 755 /var/upgrade/sair.zbase_new /var/upgrade/xwebd.zbase_new /var/upgrade/test.sh.zbase_new /var/upgrade/boot_watchdog.sh.zbase_new; sync"

# 5) 只有在上一步 MD5 全对、Wi-Fi 已连且有 IP、门禁全过时，才执行改名+sync+重启（同一条命令）
#    注意：若此刻 Wi-Fi 未就绪，必须停在步骤 4；.zbase_new 不会生效，原厂 sair 仍在跑。
& $adb shell "cd /var/upgrade && mv xwebd_persist.conf.zbase_new xwebd_persist.conf && mv use_limit_exhausted.mp3.zbase_new use_limit_exhausted.mp3 && mv boot_watchdog.sh.zbase_new boot_watchdog.sh && mv xwebd.zbase_new xwebd && mv sair.zbase_new sair && mv test.sh.zbase_new test.sh && sync && reboot"
```

重启后等 ADB 回来（约 30–60 秒），再等设备 `uptime ≥150s`。如果 `.zbase_new` 校验失败，只删除 `/var/upgrade/*.zbase_new` 即可，不影响原厂态。

## 验收（重启后 ≥150 秒；全部通过才算部署完成）

1. **进程与来源**（自定义 sair 来自 `/var/upgrade/sair`，原厂 `/usr/bin/sair` 未被替换）：
   ```powershell
   & $adb shell "pidof sair; pidof xwebd; cat /proc/$(pidof sair)/cmdline 2>/dev/null | tr '\0' ' '; echo; ps w | grep -E 'sair|xwebd|manager|launcher|audio_service|telnetd|ipgw|sair_agent|music-web|dsh_disp'"
   ```
   期望：有 `sair`、`xwebd`，cmdline 含 `/var/upgrade/sair`；没有 `telnetd`、`ipgw`、`sair_agent`、`music-web`、`dsh_disp`。仅允许原厂 manager/launcher/audio 等正常进程。
2. **存活与看门狗**：
   ```powershell
   & $adb shell "cat /proc/uptime; ls -la /var/upgrade/.boot_alive_marker /var/upgrade/.boot_crash_count /var/upgrade/.boot_happened /var/upgrade/.watchdog_triggered /var/upgrade/.boot_recovery_log 2>/dev/null; cat /var/upgrade/.boot_crash_count 2>/dev/null; echo; df -k /var/upgrade; free"
   ```
   期望：`.boot_alive_marker` 存在；`.boot_crash_count` 为 `0`；没有 `.watchdog_triggered`；`/var/upgrade` 仍有空闲；MemFree 未持续过低。
3. **xwebd 回环 API 与版本**：
   ```powershell
   & $adb shell "busybox wget -qO- http://127.0.0.1:8080/api/version; echo; busybox wget -qO- http://127.0.0.1:8080/api/assistant/status; echo"
   ```
   注意第二条会返回含 `ws_token` 等敏感字段的 JSON：**不要把原文粘贴到聊天/报告/Issue**；只看 `running/version/state/activated` 等字段，或让 `deploy.ps1 -Mode Verify` 写入脱敏的 `verify_assistant_status_safe.json`。
   期望：version 为 `1.6.3-loopback`；assistant status 含 `running:true`、`version:"4.2.6"`（激活前 state 可能不是 Idle；绑定并激活正常后到 `Idle`）。
4. **回环绑定、无 telnet/23**：
   ```powershell
   & $adb shell "cat /proc/net/tcp; cat /var/upgrade/xwebd_persist.conf; ps w | grep -E '[t]elnetd|[i]pgw|[s]air_agent|[m]usic-web|[d]sh_disp'"
   ```
   期望：`/proc/net/tcp` 中 8080 的监听行本地地址是 **`0100007F:1F90`**（127.0.0.1:8080），**不得出现 `00000000:1F90`**；无本地端口 `0017`（23）的 LISTEN；`xwebd_persist.conf` 仍为 `telnet=0`；`ps` 无被排除进程。
5. **日志标志（不要导出含正文/凭据的整份日志）**：
   ```powershell
   & $adb shell "for k in asr_engine_init wakeup_init WebSocket; do printf '%s=' \"$k\"; grep -c \"$k\" /var/upgrade/xiaozhi.log 2>/dev/null || echo 0; done"
   ```
   期望：出现唤醒引擎成功标志（`asr_engine_init`、`wakeup_init` 计数>0）及激活/WebSocket 连接日志；具体中文成功字样以版本日志为准。不要将包含对话正文/激活码/token 的整份日志提交到仓库或公开分享。
6. **激活码与账号绑定（用户侧）**：
   - 回环版下局域网不能直接打开 8080 状态页；可在 Windows 电脑用 ADB 读取本机接口并**只提取 6 位 `activation_code`**（不要输出整段 JSON），例如在 PowerShell 中 `(& $adb shell "busybox wget -qO- http://127.0.0.1:8080/api/assistant/status") -join "`n" | ConvertFrom-Json | Select-Object -ExpandProperty activation_code`。若原厂/小智屏幕本身给出了激活码，也可直接使用屏幕上的。激活码可能变动/过期，以当前状态为准。
   - 在 `https://xiaozhi.me/` 注册/登录 → 添加设备 → 输入激活码绑定 → **关闭 OTA** → 配置智能体/角色。完成后实际说唤醒词“智伴智伴”测试多轮问答、TTS 有声、停止后回 `Idle`、屏幕字幕正常。`activated:true`/`Idle` 不等于已实际对答，必须人工实测。
7. **冷重启回归与短稳**：首次验收 ≥150 秒后，再执行一次 `adb reboot`，等 ≥150 秒再次核对上述 1–4 项（`crash_count` 应仍为 0，避免 120 秒内连续重启 3 次以上触发回退）；之后保持至少约 10 分钟观察无重启/卡死，并完成一次多轮对话。

## 回滚 / 急救

1. **ADB 可用时**：只删除本包新增/缓存文件，不要 `rm -rf /var/upgrade`，不要写 NAND：
   ```powershell
   & $adb shell "rm -f /var/upgrade/sair /var/upgrade/sair_backup /var/upgrade/sair_new /var/upgrade/sair_old /var/upgrade/sair_xiaozhi /var/upgrade/xwebd /var/upgrade/xwebd_new /var/upgrade/xwebd_old /var/upgrade/boot_watchdog.sh /var/upgrade/test.sh /var/upgrade/xwebd_persist.conf /var/upgrade/use_limit_exhausted.mp3 /var/upgrade/.boot_alive_marker /var/upgrade/.boot_happened /var/upgrade/.boot_crash_count /var/upgrade/.watchdog_triggered /var/upgrade/.boot_recovery_log /var/upgrade/.ws_config /var/upgrade/.client_id /var/upgrade/.xiaozhi_sair /var/upgrade/.xiaozhi_version /var/upgrade/.mcp_endpoint /var/upgrade/xiaozhi.log /var/upgrade/xwebd.log /var/upgrade/.mem_probe.log /var/upgrade/.mem_phase.log /var/upgrade/*.new /var/upgrade/*.zbase_new; sync; reboot"
   ```
   说明：删除 `.ws_config`/`.client_id` 会丢失激活绑定缓存；若部署前 `/var/upgrade` 已有文件，按 `BACKUP_OK.txt` 与 `var_upgrade.tar` 恢复原样（只恢复原有文件），并回读哈希。
2. 重启后确认原厂 `/usr/bin/sair` 在跑、`/var/upgrade/sair` 不存在、无 `/var/upgrade/xwebd`、23/8080 不再监听；保留外部备份。
3. **循环重启/无法进 ADB**：等待看门狗短命启动计数达到阈值触发紧急回退（`boot_watchdog.sh` 阈值为 3；首次开机计 0、第二次 1、第三次 2、通常**第 4 次开机**才触发清理，删除 `sair`/`xwebd` 并重置为加固 `test.sh`）；期间可趁每次开机窗口抢 USB ADB，抢到后删除 `/var/upgrade/sair` 与 `sair_xiaozhi` 并重启回原厂。若看门狗也未恢复，保留现场，不写原始分区。
4. 外部可靠备份是 PC 上的 `deploy-staging\sair` 与 `BACKUP_OK` 目录；不要依赖设备里的 `sair_backup`（会被清理）。

## 安全与已知限制

- **回环版安全边界**：`xwebd 1.6.3-loopback` 只监听 `127.0.0.1:8080`，家庭局域网其他主机不能直接访问，但能通过 USB ADB 的人仍可控制设备。**不要降级使用 1.6.0 并暴露到不可信网络；做端口映射更禁止**。回环版相对原版依赖更大（静态 musl，133,820 B），要关注 RSS/MemFree。
- **telnet**：`test.sh` 与加固 `boot_watchdog.sh` 无 telnet 启动；`xwebd_persist.conf` 预置 `telnet=0`。部署后仍须按验收第 4 项检查无 telnetd/23；若有人/脚本经本机接口或手改持久化配置把 telnet 设为 1，回环版会重新开启它，验收时确认该文件没有被改写。
- **Wi-Fi**：sair 4.2.6 在无 Wi-Fi 时存在 50 秒看门狗重启循环；必须先连 2.4 GHz Wi-Fi 且确认 IP/外网后再让自定义 sair 生效并重启。路由器换网/改密码需在原厂可用时更新，否则可能循环重启。
- **看门狗**：只按 120 秒存活启发式计数，不能防脚本/vfat 损坏；首次开机/每次重启后至少等 150 秒再验证；不要在 120 秒内连续重启多次。
- **vfat 权限与损坏风险**：`/var/upgrade` 是 vfat，`chmod` 可能不生效；历史设备实测该分区上的二进制可执行，但每台新机仍以实际启动为准。异常断电可能损坏 vfat 文件，必须保留外部备份。
- **激活/云端**：需要用户自行到 `xiaozhi.me` 绑定、配置智能体并关闭 OTA；不包含账号/凭据。此包不保证云端长期可用；不要复用高价值账号密码，不要把 `ws_token`/激活缓存/完整日志公开。
- **未上机声明**：历史设备已验证 `sair 4.2.6 + xwebd 1.6.3-loopback` 的核心组合；GitHub 上的本包未向任何新设备写入，每台新设备仍须在设备可见后完成 G0–G3 实机验收才可宣称完成。若设备不可见，本包只是候选交付物，不算“已刷好”。

## 来源、许可与上游

- `sair 4.2.6` 来自 [tojoevan/xiaozhi-zhiban-1x](https://github.com/tojoevan/xiaozhi-zhiban-1x) main `a09991b`（`device/assistant/prebuilt/sair`，MIT License；该项目基于 [moyu929/xiaozhi-zhiban](https://github.com/moyu929/xiaozhi-zhiban)）。
- `xwebd 1.6.3-loopback` 由 tojoevan/xiaozhi-zhiban-1x 的 1.6.3 源码静态构建，相对上游仅把监听地址改为 `127.0.0.1`（MIT License）。
- `boot_watchdog.sh`、`test.sh`、`use_limit_exhausted.mp3` 来自上游/本包既有的加固初始件（上游 [moyu929/xiaozhi-zhiban](https://github.com/moyu929/xiaozhi-zhiban)，MIT License；`boot_watchdog.sh` 为去 telnet 加固版）。
- 本仓库的文档、打包与 `deploy.ps1` 同样采用 MIT License（见 [LICENSE](LICENSE)）；上游二进制/代码版权归其作者。
- 本项目与智伴、小智官方无关；请只对你自己拥有处置权的设备使用，并遵守所在地区法律和学校/单位网络规定。

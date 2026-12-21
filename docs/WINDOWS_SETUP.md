# 新电脑零基础上手：给智伴 1X 装“小智纯对话版（sair 4.2.6）”

> 适用设备：**智伴教育机器人 1X（内部型号 GS705B）**，运行原厂系统、可正常开机。
> 目标：安装当前的**小智纯对话版**用户态包（`sair 4.2.6` + `xwebd 1.6.3-loopback`），只保留小智语音对话。旧的 4.1.5 初始包仅存于 Git 历史，请勿使用。
> **明确不装**：校园网认证、网络播放器/点歌台/电脑投送、`sair_agent`、DSH/AI 副屏、提醒中心、launcher 替换、插件。
> 本仓库**不包含任何账号、激活码、`ws_token`、绑定缓存或旧设备配置**；激活时请使用**你自己的小智账号**。

本包是用户态部署方案，不是整机线刷固件：只写入机器人可写的 `/var/upgrade`（vfat，约 10 MB），**不改**只读 rootfs、`launcher`、`manager`、原始 NAND 分区或 bootloader。风险与回滚见文末，最重要的三条先记住：

1. **必须在原厂系统里先连上 2.4 GHz Wi-Fi 并有 IP，最后才让自定义 `sair` 生效并重启**；无 Wi-Fi 时自定义 `sair` 可能反复重启并触发看门狗清理。
2. **`adb devices -l` 看不到设备时不要继续**；先查数据线/机器人开机/电脑 USB 口。Windows 若完全没有任何新硬件记录，那不是缺 ADB 驱动。
3. 部署前一定先运行 `-Mode Backup` 并**把备份拷到电脑外**；不要只依赖设备内备份。

---

## 0. 准备清单

- 智伴 1X 机器人（GS705B），电量 ≥50%、稳定供电、**屏幕能亮、进入原厂界面**；首次使用/长期吃灰建议先充 15–30 分钟。
- Windows 10/11 电脑（管理员账号；建议用机箱**后置主板 USB 口**）。
- **能传数据的 USB 线**（优先用手机原装数据线，最好经另一台手机验证过能传文件；纯充电线不行）。
- 2.4 GHz Wi-Fi 的 SSID 和密码（该机 Wi-Fi 只支持 2.4 GHz；不要用 5 GHz SSID 或校园网需网页登录的网络）。
- 小智平台账号：**用你弟弟自己的账号**，在 <https://xiaozhi.me/> 注册/登录；无需也不应使用别人的已绑定账号。
- 下载官方 Android platform-tools：<https://developer.android.com/tools/releases/platform-tools>，解压到例如 `C:\platform-tools\`，确认其中有 `adb.exe`。
- 下载本仓库（GitHub 页面 Code → Download ZIP 或 `git clone`），解压到纯英文路径，例如 `C:\zhiban1x-xiaozhi-base\`（不要放在中文/OneDrive 同步冲突目录）。

---

## 1. 先确认机器人开机并连接电脑

1. 用原装/稳定充电头给机器人充电，长按电源键开机，确认屏幕亮并显示原厂界面。
2. 用**数据线**把机器人直接插到电脑**后置 USB 口**；不要经过显示器 USB Hub、扩展坞、前板延长线或键盘 Hub。
3. 插好后等 15–30 秒，Windows 可能响一声或弹出设备提示（不一定有）。
4. 在 PowerShell 检查 ADB（把 `$adb` 改成你的 `adb.exe` 路径）：

```powershell
$adb = 'C:\platform-tools\adb.exe'
& $adb version
& $adb devices -l
```

期望出现一行类似：

```text
0123456789ABCDEF       device product:Demo_7051H model:GS705B device:q88_hd
```

如果列表是空的：

- 换一根**确定能传数据**的线（能用手机传文件的那根）。
- 确认插在台式机**后置 USB 口**，并已开机进入原厂系统（不是黑屏/关机/仅充电）。
- 换电脑另一个后置 USB 口再试；不要用 USB-C 扩展坞。
- 打开 Windows「设备管理器」，插拔时看「通用串行总线控制器」「其他设备」「Android」等类别有没有新增/黄色感叹号设备。
- **重要的排查逻辑**：如果设备管理器/Windows 事件日志在插拔时**完全没有任何新设备记录**（连“未知 USB 设备”都没有），说明数据线/机器人 USB 口/机器人未进入 USB 数据模式/电脑 USB 口物理链路问题，不是缺 ADB 驱动；请换一根已验证的数据线或换一台电脑试。
- 如果出现了黄色感叹号“未知设备 / Android / ADB Interface”但 `adb devices` 为空：这是缺驱动。记录它的硬件 ID（右键设备 → 属性 → 详细信息 → 硬件 ID，可能是 `USB\VID_10D6&PID_0C02&MI_01` 等），在 Windows Update 可选更新或 Google USB Driver 中安装 ADB/WinUSB 驱动后重插；也可以先在另一台能识别该设备的电脑上确认，不要下载来历不明的“一键驱动包”。
- 如果显示 `unauthorized`：在机器人屏幕上允许 USB 调试（若原厂界面无此提示，换数据线/重插；GS705B 原厂通常为 root ADB，不需要授权弹窗）。
- 如果设备出现了但 `adb shell id` 不是 `uid=0(root)`，先停下，本包要求 GS705B 原厂 root ADB。

---

## 2. 在原厂系统里连接 2.4 GHz Wi-Fi

**在推任何文件、重启之前完成这一步。**

1. 保持机器人原厂系统运行，用机器人屏幕进入「设置 → Wi-Fi / 网络」，选择家里的 **2.4 GHz** Wi-Fi，输入密码并连接。
2. 在 PowerShell 确认已拿到 IP：

```powershell
& $adb shell "ifconfig wlan0"
```

输出中应有 `inet addr:192.168.x.x` 或 `inet 192.168.x.x`（不是 `127.0.0.1`）。最好再从机器人 ping 一下网关/外网确认连通（可选）：

```powershell
& $adb shell "ping -c 2 192.168.1.1"   # 把网关换成你的实际网关
```

> 如果原厂界面无法配网或 `wlan0` 没有 IP：**先停在这里**，不要继续部署。本包不会替你写 Wi-Fi 凭据；在不确认 Wi-Fi 的情况下安装自定义 `sair` 会进入重启循环并触发看门狗删除文件。

---

## 3. 解压本仓库并运行只读预检

在 PowerShell 中进入本仓库目录（下文以 `C:\zhiban1x-xiaozhi-base` 为例）：

```powershell
Set-Location C:\zhiban1x-xiaozhi-base
$adb = 'C:\platform-tools\adb.exe'
$ev  = 'C:\zhiban1x-evidence'
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Preflight -EvidenceDir $ev
```

`Preflight` 只读，不会写机器人。它会检查：ADB 在线且 root、设备型号/内核、原厂 `/usr/bin/sair`、`/usr/lib/libsair_asr.so`、`/etc/init.d/rcS`、`/etc/test.sh` 的 MD5、`/var/upgrade` 空间、是否已有目标文件、Wi-Fi、电量等，并把原始证据保存到 `C:\zhiban1x-evidence\preflight_*.txt`。

**预检失败就停**，常见原因：

- `No authorized online ADB device`：见第 1 节；不是部署脚本问题。
- `Unexpected original /usr/bin/sair md5` 等：这台机器的原厂固件/批次与已知 GS705B 基线不同，先不要硬刷，拍照/保存证据后再判断；本包只验证了已知 GS705B 基线。
- `Insufficient free space`：`/var/upgrade` 空间不足（本包约需 1.1 MB，脚本要求至少 2048 KB 空闲），先查满盘原因。
- `Target files already exist`：不是干净原厂基线。**不要直接加 `-AllowOverwrite`**；先备份并确认里面是什么（可能是别人改装过的机器）。

---

## 4. 备份原厂状态（必须）

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Backup -EvidenceDir $ev
```

它会：

- 重新执行只读预检；
- 用 `adb pull` 备份 `/usr/bin/sair`、`/usr/lib/libsair_asr.so`、`/usr/local/resource/duilite/saveprofile.txt`、`/etc/init.d/rcS`、`/etc/test.sh`（若路径不同会尝试 `/etc/init.d/test.sh`）、`/etc/user/def_config.bin`、`/usr/bin/manager`、`/usr/bin/launcher` 到 `C:\zhiban1x-evidence\backup\`；
- 把整个 `/var/upgrade` 用 `adb exec-out tar` 打包为 `C:\zhiban1x-evidence\backup\var_upgrade.tar`（失败时回退目录 pull）；
- 读回校验 MD5 并写 `BACKUP_OK.txt`。

**把 `C:\zhiban1x-evidence` 拷到 U 盘/另一块硬盘保存**。这个目录含设备原厂文件和可能的绑定缓存，属于设备私有备份，**不要上传到 GitHub、群聊或网盘公开链接**。

---

## 5. 部署并重启

确认第 1、2、3、4 步全过（尤其是 Wi-Fi 已连接有 IP）后：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Deploy -EvidenceDir $ev -Reboot
```

脚本会依次：

1. 核对包内 `SHA256SUMS.txt` 全部匹配；
2. 再查原厂文件哈希、Wi-Fi、空间，并确认已有 `BACKUP_OK.txt`；
3. 把 6 个上机文件先推成 `/var/upgrade/<name>.zbase_new`，回读远端 MD5 到证据目录；
4. `chmod 755`、`sync`，按顺序改名：`xwebd_persist.conf` → `use_limit_exhausted.mp3` → `boot_watchdog.sh` → `xwebd` → `sair` → `test.sh`（最后）；
5. `sync; reboot`。

> 如果脚本在 Wi-Fi 检查处拒绝（`Wi-Fi not ready`），**不要绕过**。先回到原厂系统连上 2.4 GHz Wi-Fi 并确认 `ifconfig wlan0` 有 IP；`.zbase_new` 未改名，不会生效。
> 如果在上传/校验阶段出错，原厂 `sair` 仍在运行；删除 `/var/upgrade/*.zbase_new` 即可，不用刷机。

重启后 ADB 会掉线几十秒，重新出现约需 30–60 秒；**重启后至少等 150 秒**再进行验收（看门狗的存活标记在 120 秒后生成）。

---

## 6. 验收（重启后至少 150 秒）

```powershell
Start-Sleep -Seconds 150
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Verify -EvidenceDir $ev
```

`Verify` 会检查并把你需要的脱敏结果保存到 `C:\zhiban1x-evidence\`：

- `sair` 进程存在且 cmdline 来自 `/var/upgrade/sair`；
- `xwebd` 进程存在；
- `/var/upgrade/.boot_alive_marker` 存在，`.boot_crash_count` 为 `0`，无 `.watchdog_triggered`；
- `/proc/net/tcp` 中 8080 只监听 `127.0.0.1`（`0100007F:1F90`），不是 `00000000:1F90`；
- 无 `telnetd` / `ipgw` / `sair_agent` / `music-web` / `dsh_disp` 进程；
- `/api/version` 为 `1.6.3-loopback`；
- 只保存 Assistant 状态的安全字段（`running/installed/version/state/activated/native_running`），**不保存原始 JSON/`ws_token`**。

人工看 `verify_*.txt` 与 `VERIFY_OK.txt`。首次验收通过后，再软重启一次：

```powershell
& $adb shell "sync; reboot"
Start-Sleep -Seconds 45
& $adb devices -l
# 等设备 uptime 达到 150 秒后再次运行 Verify：
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -Adb $adb -Mode Verify -EvidenceDir $ev
```

> 不要在 120 秒内连续重启多次；看门狗按短命启动次数累计，累计到阈值会在下一次开机触发回退清理（通常是第 4 次开机）。

---

## 7. 用你自己的小智账号激活

本仓库**没有**绑定任何小智账号；每台设备必须使用自己的账号激活。

1. 用电脑或手机打开 <https://xiaozhi.me/>，用**你弟弟自己的账号**注册/登录。
2. 获取本机 6 位激活码（任选其一）：
   - 看机器人屏幕上的激活提示（如果原厂/小智界面有显示）；
   - 或在电脑用 ADB 读取设备本机接口，**只提取 `activation_code`，不要把整段 JSON 发到群里**：
     ```powershell
     $adb = 'C:\platform-tools\adb.exe'
     $raw = (& $adb shell "busybox wget -qO- http://127.0.0.1:8080/api/assistant/status") -join "`n"
     ($raw | ConvertFrom-Json).activation_code
     ```
     若返回空，可能设备尚未连上小智激活服务器/已在激活流程中；确认 Wi-Fi 可访问外网、sair 日志有联网记录后重试。
3. 在小智平台点击「添加设备」，输入 6 位激活码完成绑定。
4. **关闭该设备的 OTA 开关**（防止云端后续 OTA 覆盖自定义 `sair`）。
5. 在平台配置智能体角色/模型（可自行选择豆包、DeepSeek 等，使用你自己的 API/平台配置）。
6. 在机器人旁说唤醒词 **“智伴智伴”**（根据历史固件，不是“你好小智”；若你的批次/固件不同，以实际唤醒为准），测试：
   - 多轮语音问答；
   - TTS 有声音、屏幕字幕出现；
   - 停止说话后状态回到 `Idle`；
   - 至少 10 分钟不重启、不卡死。
7. 如果平台提示该设备已绑定其他账号：不要占用/解绑别人的账号；确认是不是你自己以前绑过旧账号，或退出旧账号后在新账号重新添加。本包不包含任何可复用的旧绑定缓存。

账号激活有问题时，先保留 `C:\zhiban1x-evidence`，不要把完整日志/`ws_token`/激活码贴到公开 Issue；只描述时间、现象与脱敏状态字段。

---

## 8. 最终验收清单

- [ ] `adb devices -l` 能看到设备；`Preflight` 全部通过。
- [ ] `Backup` 完成，`C:\zhiban1x-evidence\backup\BACKUP_OK.txt` 存在且已外拷。
- [ ] Wi-Fi 2.4 GHz 已连且有 IP（`ifconfig wlan0`）。
- [ ] `Deploy` 成功，`DEPLOY_OK.txt` 存在，重启后 ≥150 秒 `Verify` 成功，`VERIFY_OK.txt` 存在。
- [ ] `sair` 来自 `/var/upgrade/sair`，`xwebd` 存在；`.boot_crash_count=0`，`.boot_alive_marker` 存在。
- [ ] `/api/version` = `1.6.3-loopback`；8080 只监听 `0100007F:1F90`；`xwebd_persist.conf`=`telnet=0`；无 telnetd/23。
- [ ] 没有任何校园网/网络播放器/agent/AI 副屏进程或文件。
- [ ] 再软重启一次并等待 ≥150 秒后 `Verify` 仍成功。
- [ ] 已用**自己的**小智账号绑定，已关闭 OTA，并实际唤醒完成多轮对话；连续使用 ≥10 分钟无重启/卡死。
- [ ] 若需无屏幕副屏等额外功能，**本包故意不包含**，不要在本包基础上偷偷叠加无关组件。

---

## 9. 回滚与急救

### 9.1 ADB 还能用

```powershell
$adb = 'C:\platform-tools\adb.exe'
& $adb shell "rm -f /var/upgrade/sair /var/upgrade/sair_backup /var/upgrade/sair_new /var/upgrade/sair_old /var/upgrade/sair_xiaozhi /var/upgrade/xwebd /var/upgrade/xwebd_new /var/upgrade/xwebd_old /var/upgrade/boot_watchdog.sh /var/upgrade/test.sh /var/upgrade/xwebd_persist.conf /var/upgrade/use_limit_exhausted.mp3 /var/upgrade/.boot_alive_marker /var/upgrade/.boot_happened /var/upgrade/.boot_crash_count /var/upgrade/.watchdog_triggered /var/upgrade/.boot_recovery_log /var/upgrade/.ws_config /var/upgrade/.client_id /var/upgrade/.xiaozhi_sair /var/upgrade/.xiaozhi_version /var/upgrade/.mcp_endpoint /var/upgrade/xiaozhi.log /var/upgrade/xwebd.log /var/upgrade/.mem_probe.log /var/upgrade/.mem_phase.log /var/upgrade/*.new /var/upgrade/*.zbase_new; sync; reboot"
```

重启后确认原厂 `/usr/bin/sair` 在运行、`/var/upgrade/sair` 不存在、23/8080 不监听。若 `Backup` 发现部署前 `/var/upgrade` 已有文件，应还原回原样（用 `var_upgrade.tar`），不要盲目整分区清空。

### 9.2 循环重启/ADB 抢不到

- 看门狗会在连续短命启动累计到阈值后，在下一次开机（通常第 4 次开机）触发紧急回退：删除 `sair`/`xwebd`/`sair_backup` 并把 `test.sh` 重写为无 telnet 的加固版，之后原厂 `/usr/bin/sair` 恢复。
- 期间每次开机 30–60 秒窗口内 ADB 可能可用；抢到就删除 `/var/upgrade/sair` 并重启回原厂，或按 9.1 清理。
- 若看门狗也没恢复，停止刷写，保留现场与证据；不要碰 `/dev/nand*`、CONFIG、RECOVERY、bootloader，也不要执行 `rm -rf /var/upgrade` 整分区清空。

### 9.3 回环版 xwebd 异常时的降级

只在 `1.6.3-loopback` 本身失败（如 `/api/version` 不是 `1.6.3-loopback` 或进程异常）且确认其他配置正确时，才考虑单独把 `xwebd` 换回上游 `1.6.0`（需要自行从上游 `moyu929/xiaozhi-zhiban` main 取对应文件；本仓库当前包已固定为回环版，不鼓励降级）。降级前必须知悉：1.6.0 在 `0.0.0.0:8080` 无认证监听，绝不可接入不可信网络。

---

## 10. 常见问题与证明边界

- **为什么先连 Wi-Fi 再刷？** `sair 4.2.6` 在没有 Wi-Fi 时会等待网络，约 50 秒触发原厂软看门狗重启；反复短命启动会触发 `boot_watchdog.sh` 清理。所有步骤中，只有 `test.sh`/`sair` 改名并重启后才启用自定义栈，所以 Wi-Fi 未就绪时停在 `.zbase_new` 阶段是安全的。
- **为什么不是上游原版 1.6.0 xwebd？** 1.6.0 对整个局域网开放无认证 8080，是安全风险。回环版仅绑定 `127.0.0.1`，小智对话功能相同，代价是激活码/状态只能通过 USB ADB 读取。
- **能只听歌/看电视/接校园网吗？** 不能，本包故意不包含这些组件。本包只解决小智语音对话（纯对话版）；`sair 4.2.6` 二进制虽含音乐播放相关代码路径，但本包不部署、不配置任何播放器/agent 服务；不要混装 `music-web`、`sair_agent`、`ipgw_boot.sh`、`dsh_disp`、launcher 等。
- **能远程用浏览器打开 8080 管理页吗？** 回环版故意不对外监听；远程软件调试需要 SSH/ADB 转发等另行设计，不在本包范围。
- **会不会变砖？** 只写 `/var/upgrade` 用户态，不动 rootfs/分区表/bootloader；最坏情况是 `/var/upgrade` 文件损坏或被看门狗清理，原厂 `/usr/bin/sair` 仍在。**但没有任何原厂全量线刷镜像/救砖包**；不要写原始 NAND 分区、不要使用来历不明固件包。请务必保留备份。
- **为什么 README 说 `4.2.6 + 1.6.3-loopback` 仍必须逐台上机验收？** `sair 4.2.6 + xwebd 1.6.3-loopback` 是历史设备上实际运行过的小智核心组合（该设备上另外叠加的校园网/播放器/agent/AI 副屏已全部剔除，不在本包）；回环版相对上游 1.6.3 只改了监听地址。但不同机器/批次/Wi-Fi 环境各不相同，本包未向任何新设备写入过，因此以你实际 `Verify` 与对话结果为准。若回环版在 G3 失败，请保留证据按回滚处理，不要硬刷。

---

## 11. 来源、许可与安全

- `sair 4.2.6` 来自 [tojoevan/xiaozhi-zhiban-1x](https://github.com/tojoevan/xiaozhi-zhiban-1x) main `a09991b`（MIT License；该项目基于 [moyu929/xiaozhi-zhiban](https://github.com/moyu929/xiaozhi-zhiban)）。
- `xwebd 1.6.3-loopback` 来自 tojoevan/xiaozhi-zhiban-1x 1.6.3 源码的本地静态构建，相对上游仅把监听地址改为 `127.0.0.1`（MIT License）。
- `boot_watchdog.sh`、`test.sh`、`use_limit_exhausted.mp3` 来自上游/本包既有的加固初始件（上游 moyu929/xiaozhi-zhiban，MIT License）。
- 本仓库的文档、打包与 `deploy.ps1` 同样采用 MIT License（见根目录 `LICENSE`）；上游二进制/代码版权归其作者。
- 不包含原厂专有固件镜像、不包含 DUI 授权补丁/闭源库、不包含第三方未知预编译包或任何账号凭据。
- 本项目与智伴、小智官方无关；请只对你自己拥有处置权的设备使用，并遵守所在地区法律和学校/单位网络规定。
- 安全提醒：USB ADB 是 root 权限入口，请使用可信电脑；不要在公共电脑上线；不要把 `ws_token`、激活缓存、完整日志或本机备份上传到公开处。

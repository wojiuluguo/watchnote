# 在电脑上跑腕记（插件开发者用）

目标：不用手表、不装 APK 到别人手机上，**在电脑上把腕记原样跑起来**，插件出错马上能看见。

为什么必须用模拟器、不能用网页预览：腕记的界面是 Compose，插件把 App 干崩的那类异常（4.1.34 那次 `Vertically scrollable component was measured with an infinity maximum height constraints`）发生在**测量阶段**，只有真渲染才复现得出来。网页预览做得再像也测不出这个。

---

## 一次性准备（只做一次）

### 0. 已经装好的
- Android SDK：`C:\Users\ioo\AppData\Local\Android\Sdk`
- `cmdline-tools\latest`（sdkmanager / avdmanager）
- Wear OS 镜像：`system-images;android-34;android-wear;x86_64`（4.1 GB，和她手表的 API 34 对齐）
- AVD：`wristnote_wear34`

### 1. 打开硬件加速（**要管理员，只能你来做**）

现在 `emulator -accel-check` 说的是：

```
6
Android Emulator hypervisor driver is not installed on this machine
```

而 `ioo` 这个账户**不在 Administrators 组**里（Windows 10 家庭版，也没有 Hyper-V / WHPX 可选功能可开），所以这一步只能你用管理员账户做：

1. 右键 `enable-acceleration.bat` → **以管理员身份运行**
2. 它会装 AEHD 驱动（`extras;google;Android_Emulator_Hypervisor_Driver` + `silent_install.bat`），再自己跑一次 `-accel-check`
3. 提示成功就**重启一次 Windows**
4. 回来跑 `setup-emulator.ps1` 复查

不装驱动会怎样：实测用 `-accel off` 纯软件模拟，qemu 直接以 `0xC0000005`（访问冲突）退出，根本起不来。

### 2. 复查

```powershell
.\setup-emulator.ps1          # 会再查一次加速、确认镜像和 AVD
```

---

## 日常怎么用

```powershell
.\dev-loop.ps1
```

做四件事：编译 `:app:assembleRelease` → 起模拟器（无窗口）→ `adb install -r` → 启动腕记，最后把
插件日志（`logcat -s WristPlugin`）挂在终端里。加 `-NoBuild` 跳过编译，`-ClearLog` 先清日志。

```powershell
.\build-plugin.ps1 -Src C:\dev\my-plugin -Push
```

把你自己的 Java 插件编成 `.wplugin`（javac → d8 → zip，和官方那条链完全一样），`-Push` 会推到
`/sdcard/Download/`；然后在腕记里走 **设置 → 插件 → 第三方插件 → 选择文件安装**。

插件目录只要两样东西：

```
my-plugin\
  plugin.json        # 清单：schemaVersion=1、id、name、version、minApi、entryClass…
  src\**\*.java     # 你自己写的外置插件源码
```

> `id` 不能用 `com.ioo.watchnote` 前缀（官方保留），自己起 `com.example.xxx`。

---

## 插件出错在哪儿看（三个出口）

| 出口 | 位置 | 适合 |
|---|---|---|
| **App 内诊断日志**（4.1.36 起） | 设置 → 插件 → 从最上边往下滑 → **更多信息 → 诊断日志** | 手表上直接看，不用连电脑 |
| **logcat** | `adb logcat -s WristPlugin` | 电脑上跟，带完整堆栈 |
| **安装页的失败原因** | 第三方插件页，安装失败会写明原因 | 装不上时 |

4.1.36 之前，插件出错只有一句 toast，日志什么都不写——所以那会儿「看自己的插件有什么问题」是句空话。

记录范围：按钮回调、卡片动作、页面动作（`UIPage.onAction`）、画布点击/拖动、画布每条绘制指令、安装失败（类加载 / 注册被拒 / 抛异常）、连续出错自动停用。

---

## 已知限制

- 镜像 4.1 GB；C 盘现在剩约 24 GB。
- 内存 7.8 GB 够跑一个模拟器，但别同时开一堆浏览器标签。
- 模拟器是「手表尺寸」的圆屏，字体小；截图看界面比肉眼看方便。
- 没有真机也能测插件，但**最终还得上手表**验一次触感和性能。

## 目录

```
docs\pc-dev\
  README.md                 本文
  setup-emulator.ps1        镜像 / AVD / 加速检查（可重复跑）
  dev-loop.ps1              编译 + 起模拟器 + 安装 + 启动 + 看日志
  build-plugin.ps1          Java 插件 → .wplugin（可选推送到设备）
  enable-acceleration.bat   装 AEHD 驱动（需管理员，一次性）
```

> 脚本一律是纯 ASCII：Windows PowerShell 5.1 会按 ANSI 读没有 BOM 的 UTF-8 文件，里面写中文会直接把脚本解析崩掉（这个坑踩过）。

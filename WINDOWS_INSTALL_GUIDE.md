# Windows 电脑免费编译并安装「酣眠守卫 SnoreGuard」原生 iOS App 指南

无需 Mac、无需购买 99 美元苹果开发者账号，全程免费 5 分钟搞定！
装好原生 App 后支持：**按电源键彻底锁屏整夜后台监测**、**每 60 秒实时云端存档**、**每天 `01:00 → 07:00` 定时自动值守与停录**、**机身麦克风独立收音不抢蓝牙耳机音质**，数据自动同步至你的华为云 `https://124.70.89.149`。

---

## 第一步：用 GitHub 免费云端 Mac 自动编译 `.ipa`（约 3 分钟）

1. 登录 [GitHub](https://github.com)（没有账号免费注册一个），点右上角 **`+` → `New repository`**，仓库名填 `snoreguard-ios`（选 Public 或 Private 都行，Public 无限免费编译），点 **Create repository**。
2. 把你下载解压好的 `SnoreGuard-iOS-GitHub` 文件夹里的内容推送上去（两种方式二选一）：
   - **方式 A（推荐，最稳，3 行命令）**：在解压后的文件夹空白处右键 → **「在终端中打开」**（或 PowerShell），执行（把 `<你的GitHub用户名>` 换成你的用户名）：
     ```powershell
     git init
     git add .
     git commit -m "build ios ipa"
     git branch -M main
     git remote add origin https://github.com/<你的GitHub用户名>/snoreguard-ios.git
     git push -u origin main
     ```
   - **方式 B（网页直接上传，不用装 Git）**：先在 Windows 文件夹顶部点「查看 → 显示 → 勾选 **隐藏的项目**」（确保能看到 `.github` 文件夹），然后在 GitHub 新仓库页面点 **`uploading an existing file`**，把文件夹里的 `.github` 和 `ios` 一起拖进去点 **Commit changes**。
3. 上传后，在 GitHub 仓库顶部点 **`Actions`** 标签：
   - 会自动开始跑 **`Build iOS IPA (SnoreGuard)`**（如果没自动跑，点左侧它再点右侧 **`Run workflow`**）。
   - 等大约 2 分钟变绿 ✅ 后，点进去滑到最底部 **Artifacts**，点 **`SnoreGuard-iOS-IPA`** 下载，解压得到 **`SnoreGuard.ipa`**！

---

## 第二步：在 Windows 上把 `SnoreGuard.ipa` 装进 iPhone（约 2 分钟）

1. 在 Windows 上安装 **iTunes**（从微软商店或苹果官网装桌面版）和免费的 **[Sideloadly](https://sideloadly.io/)**。
2. 用数据线把 iPhone 连上 Windows 电脑，手机弹窗点 **「信任此电脑」**。
3. 打开 **Sideloadly**：
   - 把刚才下载的 **`SnoreGuard.ipa`** 拖进左侧 IPA 图标框。
   - 填写你的普通 **Apple ID 邮箱**，点 **Start**（首次会要求输入 Apple ID 密码和 6 位双重验证码，仅直接发给苹果服务器用于生成个人签名证书）。
   - 等进度条显示 **`Done`**，手机桌面上就出现 **「酣眠守卫」** 图标了！
4. **首次打开授权（只做一次）**：
   - 打开 iPhone **「设置」→「通用」→「VPN 与设备管理」** → 点你的 Apple ID → 点 **「信任」**。
   - iOS 16 及以上如提示打开开发者模式：进入 **「设置」→「隐私与安全性」→ 最底部「开发者模式」→ 打开并重启一次**。
5. 打开 **「酣眠守卫」** App，首次允许麦克风与通知权限即可！

> **关于 7 天续签提示**：免费 Apple ID 自签 App 有效期为 7 天；Sideloadly 支持开启「自动刷新（Wi-Fi 自动续签）」，只要电脑和 iPhone 在同一 Wi-Fi 下就会后台自动续期，无需插线重装。

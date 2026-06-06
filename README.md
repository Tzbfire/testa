# 每日小记

一个 Flutter 日记 App，支持：

- 选择日期写日记
- 编辑已保存日记
- 每次保存生成一个版本
- 查看某一天的版本历史
- 查看与上一个版本的差异
- 恢复旧版本
- 删除当前内容时保留历史版本
- GitHub Actions 自动构建 Android APK 和无签名 iOS IPA

## Git 风格设计

| App 操作 | 类似 Git 的概念 |
| --- | --- |
| 写日记 | 修改文件 |
| 提交版本 | commit |
| 查看版本 | git log |
| 查看差异 | git diff |
| 恢复版本 | revert |
| 版本 ID | short hash |

恢复旧版本不会删除历史，而是新增一个“恢复到 xxx”的版本，类似 `git revert`，更加安全。

## 本地运行

先确保已经安装 Flutter，然后运行：

```bash
flutter create --platforms=android,ios --org com.tzbfire --project-name daily_diary_git .
flutter pub get
flutter run
```

## 本地打包 APK

```bash
flutter build apk --release
```

生成文件：

```text
build/app/outputs/flutter-apk/app-release.apk
```

## 本地构建 iOS

iOS 需要 macOS + Xcode。

```bash
flutter build ios --release --no-codesign
```

要生成可安装到真实 iPhone 的 IPA，需要 Apple Developer 账号、证书和 provisioning profile。

## GitHub Actions 自动编译

推送到 GitHub 后，`.github/workflows/flutter-build.yml` 会自动执行：

- Android：生成 `daily-diary-apk`
- iOS：生成 `daily-diary-ios-unsigned-ipa`

在 GitHub 仓库页面进入：

```text
Actions -> 选择最新 workflow -> Artifacts
```

即可下载构建产物。

## 推送到目标仓库

仓库地址：

```text
https://github.com/Tzbfire/testa.git
```

如果仓库为空，可以在本地执行：

```bash
git clone https://github.com/Tzbfire/testa.git
cd testa
cp -R /path/to/daily_diary_git_repo/. .
git add .
git commit -m "Add Flutter diary app with version history"
git branch -M main
git push origin main
```

不要把 GitHub token、Apple 证书、签名密码提交到仓库。

## 数据说明

当前版本使用 `shared_preferences` 把日记和版本历史保存到本机。适合作为原型或轻量日记 App。

正式上线前建议继续升级：

- 本地加密
- 指纹 / Face ID 解锁
- SQLite / Isar / Hive 等数据库
- 云同步
- 备份和导出
- 正式 Android / iOS 签名

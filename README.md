# m

A new Flutter project.

## 目录结构

lib/
├── app/
│ ├── app.dart # 应用程序入口
│ └── routes.dart # 路由配置
├── core/
│ ├── constants/ # 常量定义
│ ├── errors/ # 错误处理
│ ├── theme/ # 主题配置
│ │ ├── app_colors.dart
│ │ ├── app_themes.dart
│ │ └── theme_provider.dart
│ └── utils/ # 工具类
├── data/
│ ├── models/ # 数据模型
│ ├── repositories/ # 数据仓库
│ └── services/ # API 服务
│ └── api_client.dart
├── di/ # 依赖注入
│ └── service_locator.dart
├── features/ # 功能模块
│ └── feature_name/ # 具体功能
│ ├── data/
│ ├── domain/
│ └── presentation/
│ ├── pages/
│ ├── widgets/
│ └── providers/
├── i18n/ # 国际化
│ ├── translations/
│ │ ├── en.dart
│ │ └── zh.dart
│ └── i18n.dart
├── shared/ # 共享组件
│ ├── widgets/
│ └── providers/
└── main.dart # 程序入口文件


## 代码质量

- 遵循 Flutter 最佳实践
- 使用 Riverpod 进行状态管理
- 使用 Dio 进行网络请求
- 代码格式化使用 Flutter 官方的 dartfmt
- 代码分析使用 Flutter 官方的 dartanalyzer
- 代码风格使用 Flutter 官方的风格指南
- 注释详细，遵循 Doxygen 风格
- 命名规范清晰，遵循驼峰命名法
- 代码结构清晰，易于维护
- 避免重复代码，使用封装好的组件和库
- 单元测试覆盖率达到 80% 以上
- 集成测试覆盖率达到 80% 以上
- 代码变更需要经过 Code Review
- 代码变更需要更新文档
- 代码变更需要更新版本号


## 质量检测命令

### 代码格式化

flutter format lib

### 代码分析

flutter analyze lib

dart fix --apply lib


### 自动生成 toJson

flutter pub run build_runner build


## App 发版

### 版本号规则

- 两端统一使用 `pubspec.yaml` 活动行 `version: 版本名+build号` 格式（如 `version: 2.0.29+1`）
- 版本名保持 `2.0.29` 不变，每次发版只递增 `+N`（如 `+1` → `+2`），iOS 无需反复提交新版本审核
- 安卓 `versionCode` 取 `+N`，`versionName` 取 `2.0.29`；iOS 版本名取 `2.0.29`，构建号取 `+N`
- 注意：不要删除 `+N`，CI 依赖它解析 iOS 构建号

### iOS 发版（GitHub Actions）

1. 递增 `pubspec.yaml` 的 `+N`（如 `2.0.29+1` → `2.0.29+2`），有代码变更先提交
2. 推送 subtree 触发打包：

   ```bash
   git subtree push --prefix=mobile-ui/app githup main
   ```

   远程 `githup` = `github.com/zhaohuaishuai/star-like-background.git`
3. `deploy-ios.yml` 用 sed 解析 pubspec 活动行得到 `FLUTTER_BUILD_NAME`（如 2.0.29）与 `FLUTTER_BUILD_NUMBER`（`+N`），手动触发时可用 `build_number` 输入覆盖构建号
4. Actions 跑完自动上传 App Store Connect，到 TestFlight 确认新构建
5. 进度查看：https://github.com/zhaohuaishuai/star-like-background/actions

### 安卓发版

1. 递增 `pubspec.yaml` 活动行 `+N`（如 `2.0.29+1` → `2.0.29+2`）并提交
2. 构建 release APK：

   ```bash
   flutter build apk --release
   # 产物：build/app/outputs/flutter-apk/app-release.apk
   ```

3. 上传 OSS 并发布版本记录（接口 base：`https://api.top237.top/ry-api`，请求头 `Authorization: Bearer <管理端令牌>`，令牌可缓存于 `/tmp/ry_api_token.txt`，过期需重新获取）：

   ```bash
   # VER 填版本名（不带 +N），与 App 读取的 versionName 保持一致
   # VER 填完整版本号（版本名+build号），与 App 端拼接出的版本号保持一致
   VER=2.0.29+1
   TOKEN=$(cat /tmp/ry_api_token.txt)
   # ① 获取预签名上传地址（响应 msg 即 PUT URL）
   URL=$(curl -s -H "Authorization: $TOKEN" \
     "https://api.top237.top/ry-api/start/appversion/get_oss_url?fileName=app/app-release-$VER.apk" \
     | python3 -c "import json,sys; print(json.load(sys.stdin)['msg'])")
   # ② 上传 APK（Content-Type 必须置空）
   curl -X PUT -H "Content-Type:" -T build/app/outputs/flutter-apk/app-release.apk "$URL"
   # ③ 发布版本记录
   curl -H "Authorization: $TOKEN" -H "Content-Type: application/json" \
     -X POST "https://api.top237.top/ry-api/start/appversion" \
     -d '{"version":"'$VER'","context":"更新说明","downpath":"https://oss.top237.top/app/app-release-'$VER'.apk","isShow":1}'
   # ④ 验证最新版本
   curl -s "https://api.top237.top/ry-api/start/appversion/new"
   ```

4. `/new` 返回新版本后，App 内更新提示即生效

### 通用约定

- 每次代码变更都提交，遵循 chinese-commit-conventions（type 英文 + 中文 scope/subject，body 中文）
- 发版完成后推送到 origin（Gitee）master；仅文档变更不必 subtree 推送，避免无谓触发 iOS 构建
- 发版后手动验证即可，不需要自动化测试
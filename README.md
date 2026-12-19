# 灵动岛（IslandCore）

独立的 iOS 灵动岛配置与文件工具项目。

## 当前已提交
- 中文 SwiftUI 灵动岛主界面与设备信息检测。
- 布局参数模型（只生成候选方案，不会伪称已修改系统）。
- 授权文件访问接口与 App 沙盒内安全访问实现。
- 用户选择文件的安全范围访问入口。
- 安全写入、SHA-256 校验、失败回滚与持久化备份目录。
- App 沙盒文件管理：导入、新建、查看、文本编辑和删除。
- Plist XML/二进制解析、编辑、原格式保存与备份恢复。
- ZIP 创建与安全解压（路径穿越检查、条目数和解压大小限制）。
- XcodeGen 工程定义、模拟器编译与 iOS 真机未签名 IPA 打包工作流。

## 正在迁移的旧应用功能
文件浏览、Plist、SQLite、十六进制查看、ZIP、回收站、分享、快捷指令、缓存和主题等模块仍需逐项迁移与适配，尚未全部完成。具体状态见 [MIGRATION.md](MIGRATION.md)。

## 权限说明
本项目只通过 iOS 公开 API、App 自身沙盒和用户明确授权的文件 URL 访问文件。不会将签名、App Group 或普通沙盒 API 宣称为系统级权限。其他 App 容器和系统保护目录在没有合法授权时会显示不可用。

## 构建
GitHub Actions 会先编译 iOS Simulator，再构建 iOS 真机 Release App 并打包为 `LingDongDao.ipa`，上传为 `LingDongDao-unsigned-IPA` artifact。该 IPA 未签名，需使用合法签名证书/工具签名后才能安装；真机运行与功能验证仍待完成。

## 许可证
迁入代码保留其适用的 GPL-3.0-or-later 版权和许可声明。

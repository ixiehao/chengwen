# 验证范围与结论

## 版本记录

0.9.7 build 909 的验证覆盖关于窗口、版本复制与离线许可、操作图标、资源读取、Rosetta 界面回归、下载状态与音频完整性。对应源码的自动检查结果见 [GitHub Actions](https://github.com/ixiehao/chengwen/actions)，安装包与校验值见 [Releases](https://github.com/ixiehao/chengwen/releases)。公开 CI 只报告验证结果，完整日志及逐轮数据保存在受控位置。

历史匿名样本见 [0.8.0 摘要](backend-validation/native-080-anonymous.json)和 [0.7.0 摘要](backend-validation/native-070-anonymous.json)。它们是当时每源一个样本的结果，不能推断当前全曲库、会员歌曲或长期下载成功率。

## 可复现验证

执行 `python3 scripts/validate.py`，环境与分项命令见[开发指南](DEVELOPMENT.md)。门禁检查许可证、公开文件、宿主故障注入、Swift 逻辑和原生窗口、双架构 Release 编译，以及源码导出后在独立路径重新构建。

界面回归覆盖全选、输入与下拉框、长列表滚动和筛选、旧按钮身份、任务取消/重试和状态变化、详情窗口与键盘操作。网络、账号和存储测试使用合成响应、隔离数据及本地服务。完整媒体检查覆盖五种导出格式、截断与坏帧拒绝、解码及时长校验、同名与符号链接保护。

## 安装与限制

双架构包按[打包流程](PACKAGING.md)核对签名、CPU、最低系统、许可、源码摘要、镜像布局及安装副本。Apple Silicon 原生运行、Rosetta、交叉编译与实体 Intel 分别记录，部署目标不等于旧系统实测。macOS 12、实体 Intel 和真实会员账号需要获授权的独立验收。

搜索有结果、少量试读成功、匿名整首已验证和登录整首已验证是不同结论。平台返回权限限制、试听或安全挑战时停止对应请求；合成测试不替代真实平台授权和风控验收。

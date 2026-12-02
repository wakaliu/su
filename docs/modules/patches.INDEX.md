# patches 模块索引

## 约定

- 每个补丁文件顶部或改动行附近标注 `// [su]`
- 本表登记：ID、目的、触达文件、验证方式
- 由 `scripts/apply-patches.ps1` 幂等应用到 `vendor/vscode`（bootstrap / build-win 调用）

| ID | 文件 | 目的 | 验证 |
|----|------|------|------|
| 0001-skip-copilot-shim | `patches/0001-skip-copilot-shim.md` → `build/lib/copilot.ts` | OSS 跳过 Copilot 时，打包不因 ripgrep shim throw 失败 | `vscode-win32-x64-ci` 成功且日志可见 skip |
| 0002-tsgo-exit2-tolerance | `patches/0002-tsgo-exit2-tolerance.md` → `build/lib/tsgo.ts` | tsgo 原生崩溃（exit 2 且 0 条 error 行）不阻断打包；真实类型错误仍挡构建 | CI 日志见 `[su] tsgo exited ... treating as non-blocking`，链条继续 |
| 0003-menubar-help | `patches/0003-menubar-help.md` → `menusExtensionPoint.ts` | 允许扩展贡献「帮助 / 首选项」菜单（否则「用户手册」被静默丢弃） | 帮助菜单可见「用户手册」 |
| 0004-workbench-icon | `patches/0004-workbench-icon.md` → `src/vs/workbench/browser/media/code-icon.svg` | 用同一 `su` 字标替换自绘标题栏应用图标 | Windows 自绘标题栏左上角显示 `su` |
| 0005-product-version | `patches/0005-product-version.md` → About 对话框与 `product.ts` | About 显示 su 产品版本，同时保留上游扩展兼容版本 | `Version` 显示 `0.6.1`；`engines.vscode` 兼容性不变 |

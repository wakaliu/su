# 0005-product-version

## 目的

桌面版「关于」与「复制」应显示 su 发版号，而不是上游 Code-OSS 的 `1.136.1-oss`。构建时 Gulp 会写入上游 `product.json.version`，该值还用于扩展 `engines.vscode` 兼容性判断，不能用 su 发版号覆盖。

## 触达文件

- `vendor/vscode/src/vs/base/common/product.ts`
- `vendor/vscode/src/vs/platform/dialogs/electron-browser/dialog.ts`
- `vendor/vscode/src/vs/workbench/browser/parts/dialogs/dialog.ts`

## 改动

`scripts/apply-branding.ps1` 从 `branding/version.json` 注入独立的 `product.json.suVersion`。`scripts/apply-patches.ps1` 幂等添加可选字段并让桌面「关于」优先读取它；没有该字段时仍显示上游版本。保留上游的安装类型和 Universal 后缀。

## 验证

- 桌面产物的 `resources/app/product.json` 同时含有 `suVersion: "0.6.1"` 和原有上游 `version`。
- 原生及自定义「关于」及复制的首行以 `Version: 0.6.1` 开头；扩展兼容性保持不变。

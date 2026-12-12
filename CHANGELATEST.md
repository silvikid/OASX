# v0.3.32

## 修复 | Fixed

- Windows 构建恢复。GitHub 的 windows-2022 镜像不再提供 unzip，Flutter 安装
  步骤因此失败，v0.3.31 没有产出安装包。构建流程改为先补好 unzip 再安装 Flutter。

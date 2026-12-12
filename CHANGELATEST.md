# v0.3.34

## 修复 | Fixed

- Windows 构建恢复。镜像不再提供 unzip，Flutter 安装步骤因此失败，v0.3.31 到
  v0.3.33 都没有产出安装包。构建流程改为用 csc 现场编译解压工具，不依赖系统 unzip。

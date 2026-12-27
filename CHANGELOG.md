# Changelog

## v1.1.0 (2026-12-27)

Example projects for macOS and Windows, and 36 ways to open images.

The images and the processing results are the same as in v1.0.0. What is new:

- **`easyqc_ISYB_mac`, `easyqc_ISYB_windows`**: the example project for macOS and for Windows. With `easyqc_ISYB_linux` it is now one project for three systems. The list, the four modules (`anatomy`, `anatprep`, `coregistrationHCP`, `checkSFC`) and the rating items are the same; only the commands and the locations of the programs differ.
- **`easyqc_viewers_linux`, `easyqc_viewers_mac`, `easyqc_viewers_windows`**: 36 ways to open images, one module each, as in chapter 6 of the EasyQC documentation.
- **`viewer_examples/`**: the streamlines, pictures and web pages that these viewer projects open.

What changed: `README.md` now explains how to open the projects on each system and where to set the programs; `DATA_TERMS.md` states the licenses of the new files; in `easyqc_ISYB_linux` the recorded software versions were removed, the `passQC` result column is now saved with the project, and the MRIcroGL commands no longer contain `gl.opacity(1,30)`, which has no effect.

**To use it:** install [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 or newer. Download `EasyQC-ISYB.zip`, check it with `EasyQC-ISYB.zip.sha256`, and unpack it to a path without spaces. In EasyQC choose “Project management › Import project” and select the project for your system. Step by step: `README.md`.

If you have v1.0.0, keep your copy of the images and replace only the files listed below.

## 中文

示例项目补齐了 macOS 和 Windows，另外新增 36 种打开影像的方式。

影像和处理结果和 v1.0.0 相同。新增的是：

- **`easyqc_ISYB_mac`、`easyqc_ISYB_windows`**：macOS 和 Windows 的示例项目。加上 `easyqc_ISYB_linux`，同一个项目现在有三个系统的版本。名单、四个模块（`anatomy`、`anatprep`、`coregistrationHCP`、`checkSFC`）和评分项都相同，只有命令和软件的位置不同。
- **`easyqc_viewers_linux`、`easyqc_viewers_mac`、`easyqc_viewers_windows`**：36 种打开影像的方式，每种一个模块，和 EasyQC 说明书第 6 章一致。
- **`viewer_examples/`**：这些看图示例项目用到的示踪线、图片和网页。

改动的：`README.md` 讲清了在三个系统上怎样打开项目、在哪里设置软件；`DATA_TERMS.md` 写明了新增文件的许可；`easyqc_ISYB_linux` 里去掉了记录的软件版本，项目里现在保存了 `passQC` 结果列，MRIcroGL 的命令删去了不起作用的 `gl.opacity(1,30)`。

**怎样使用：** 安装 [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 或更新的版本。下载 `EasyQC-ISYB.zip`，用 `EasyQC-ISYB.zip.sha256` 核对，解压到没有空格的路径。在 EasyQC 里点“项目管理 › 导入项目”，选自己系统的项目。分步说明见 `README.md` 的中文部分。

已经有 v1.0.0 的，影像不用重新下载，只替换下面列出的文件。

## v1.0.0 (2026-12-25)

First release

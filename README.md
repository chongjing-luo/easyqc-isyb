# EasyQC demo: ISYB

[中文](#中文)

Five subjects (`001`–`005`) with one T1 image and one resting-state fMRI each, the results of three pipelines, and a finished EasyQC project that checks them.

**Download:** [EasyQC-ISYB.zip](https://github.com/chongjing-luo/easyqc-isyb/releases/latest) (about 870 MB). The GitHub repository holds only the text files: this page, the project and the scripts. The images are in the zip of each release.

```text
ISYB/
├── easyqc_ISYB_linux/   the EasyQC project
├── BIDS/                original images
├── SUBJECTS_DIR/        FreeSurfer
├── CCS_DIR/             preprocessing of the functional images
├── HCP_DIR/             results in standard space
├── SFC/                 seed-based functional connectivity
├── surfmodels/          standard surfaces
└── scripts/             the code that processed the data
```

## Try it

1. Install [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 or newer and unpack this folder anywhere. Keep the project beside the data.
2. In EasyQC choose “Project management › Import project” and select `easyqc_ISYB_linux`, then “Open project”.
3. Open “QC modules” and choose “Start QC” for a module whose program you have:

| Module | What is checked | Program |
|---|---|---|
| `anatomy` | only opens the raw T1 image; good for a first try | Freeview, part of FreeSurfer |
| `anatprep` | head motion, skull stripping, surface reconstruction | [MRIcroGL](https://www.nitrc.org/projects/mricrogl) and Freeview |
| `coregistrationHCP` | functional image against the surfaces, standard space | Connectome Workbench (`wb_view`) |
| `checkSFC` | maps of functional connectivity | Connectome Workbench (`wb_view`) |

`anatomy` uses 1 to 3. The other modules use 0 to 3: complete failure, severe flaw, slight flaw, no visible flaw. A few items already have a rating by `rater1`, as examples. The result association `anat` brings the three ratings of a T1 image to the functional image of the same subject.

The paths to the data follow the project, nothing has to be changed. MRIcroGL is expected at `/opt/MRIcroGL/MRIcroGL`; if it is elsewhere, change the constant `mricrogl_dir`, on macOS to `/Applications/MRIcroGL.app/Contents/MacOS/MRIcroGL`. The project is the same on Linux and macOS. `freeview` and `wb_view` must run in a terminal.

`coregistrationHCP` writes a scene file into `HCP_DIR/<subject>/MNINonLinear/Results/rest/`, so this folder must be writable. Ratings go to `RatingFiles/` in the project. The modules use the rater name `rater1`; replace it with your own.

## Processing scripts

EasyQC does not need `scripts/`; the folder shows how the results were made. The input is `BIDS/`, the order is:

| Script | What it does | Writes to |
|---|---|---|
| `ccs_pre_bids2ccs.py` | copies the images into the CCS layout | `CCS_DIR/` |
| `ccs_prep_all_01_anat.sh` | T1 image: denoising, brain mask, FreeSurfer | `CCS_DIR/`, `SUBJECTS_DIR/` |
| `ccs_prep_all_02_func.sh` | functional image; calls `ccs_01` to `ccs_05` | `CCS_DIR/` |
| `ccs_prep_all_03_fs2ciftify.sh` | results in standard space, with ciftify | `HCP_DIR/` |
| `calSFC.m` | seed-based functional connectivity, uses `idx2index/` | `SFC/` |

Run them on a copy, not in this folder. The header of each script lists the software it needs. The paths are given as options or at the top of a script. This package holds only the files that the EasyQC modules open, so `calSFC.m` needs the output of the earlier steps first.

The `ccs_01` to `ccs_05` steps and `ccs_core_fast4corr.m` come from the [Connectome Computation System](https://github.com/zuoxinian/CCS) by Xi-Nian Zuo and colleagues, some of them modified. Please credit it when you use them.

## Terms and citation

The images, the standard surfaces and the scripts have different owners. Read [DATA_TERMS.md](DATA_TERMS.md) before you use or share them. When you use the images, please cite:

> Gao, P., Dong, H.-M., Liu, S.-M., et al. (2022). A Chinese multi-modal neuroimaging data release for increasing diversity of human brain mapping. *Scientific Data*, 9, 286. https://doi.org/10.1038/s41597-022-01413-3

## 中文

五名被试（`001`–`005`），每人一个 T1 像和一个静息态功能像，带着三个流程的结果，以及一个配好的 EasyQC 项目。

**下载：**[EasyQC-ISYB.zip](https://github.com/chongjing-luo/easyqc-isyb/releases/latest)（约 870 MB）。GitHub 仓库里只有文字文件：本页、项目和脚本；影像在每个版本的压缩包里。

1. 安装 [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 或更新的版本，把这个文件夹解压到任意位置。项目和数据要放在一起。
2. 在 EasyQC 里点“项目管理 › 导入项目”，选 `easyqc_ISYB_linux`，再点“打开项目”。Linux 和 macOS 用同一个项目。
3. 到“质控模块”，启动一个你装了对应软件的模块：

| 模块 | 检查什么 | 软件 |
|---|---|---|
| `anatomy` | 只打开 T1 原图，适合熟悉操作 | Freeview |
| `anatprep` | 头动、颅骨剥离、皮层重建 | MRIcroGL 和 Freeview |
| `coregistrationHCP` | 标准空间里功能像和皮层面的配准 | wb_view |
| `checkSFC` | 功能连接图的质量 | wb_view |

`anatomy` 用 1–3 分，其他模块用 0–3 分：完全失败、严重瑕疵、轻微瑕疵、未见瑕疵。少数条目已有 `rater1` 的评分，作为示例。结果关联 `anat` 把结构像的三项评分带到同一名被试的功能像上。

数据路径跟着项目走，不用改。MRIcroGL 默认在 `/opt/MRIcroGL/MRIcroGL`，装在别处时改常量 `mricrogl_dir`，macOS 填 `/Applications/MRIcroGL.app/Contents/MacOS/MRIcroGL`。`freeview`、`wb_view` 要能在终端里运行。

`coregistrationHCP` 会在 `HCP_DIR/<被试>/MNINonLinear/Results/rest/` 里写一个场景文件，所以这个文件夹要能写。评分保存在项目的 `RatingFiles/` 里。模块的质控员是 `rater1`，换成你自己的名字。

`scripts/` 是处理这批数据的代码，用 EasyQC 时不需要。顺序见上面的表：整理成 CCS 目录 → 结构像 → 功能像 → 标准空间 → 功能连接。请在数据的副本上运行，不要直接在这个文件夹里跑；每个脚本开头写着需要的软件。这个包只留了 EasyQC 模块要打开的文件，所以 `calSFC.m` 要先跑完前面几步才有输入。`ccs_01` 到 `ccs_05` 和 `ccs_core_fast4corr.m` 来自左西年等人的 [CCS](https://github.com/zuoxinian/CCS)，部分有修改，使用时请注明。

影像、标准表面和脚本各有来源，使用或转发前请看 [DATA_TERMS.md](DATA_TERMS.md)。使用影像时请引用上面的 Gao et al. (2022)。

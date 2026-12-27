# EasyQC demo: ISYB

[中文](#中文)

Five subjects (`001`–`005`) with one T1 image and one resting-state fMRI each, the results of three pipelines, the scripts that made them, and finished EasyQC projects for Linux, macOS and Windows that check them.

**Download:** [EasyQC-ISYB.zip](https://github.com/chongjing-luo/easyqc-isyb/releases/latest) (about 870 MB). The GitHub repository holds only the small files: this page, the projects, `viewer_examples` and the scripts. The images are in the zip of each release.

```text
ISYB/
├── easyqc_ISYB_linux/        ┐
├── easyqc_ISYB_mac/          │ the example project, one for each system
├── easyqc_ISYB_windows/      ┘
├── easyqc_viewers_linux/     ┐
├── easyqc_viewers_mac/       │ 36 ways to open images, one module each
├── easyqc_viewers_windows/   ┘
├── BIDS/                     original images
├── SUBJECTS_DIR/             FreeSurfer
├── CCS_DIR/                  preprocessing of the functional images
├── HCP_DIR/                  results in standard space
├── SFC/                      seed-based functional connectivity
├── surfmodels/               standard surfaces
├── viewer_examples/          streamlines, pictures and web pages for easyqc_viewers
└── scripts/                  the code that processed the data
```

## Try it

1. Install [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 or newer and unpack this folder anywhere; its path must have no spaces. Keep the projects beside the data.
2. In EasyQC choose “Project management › Import project” and select `easyqc_ISYB_linux`, `easyqc_ISYB_mac` or `easyqc_ISYB_windows`, then “Open project”.
3. On the page “Constants”, check where your programs are (see below). A program that you do not have can stay as it is.
4. Open “QC modules” and choose “Start QC” for a module whose program you have:

| Module | What is checked | Program |
|---|---|---|
| `anatomy` | only opens the raw T1 image; good for a first try | Freeview, part of FreeSurfer |
| `anatprep` | head motion, skull stripping, surface reconstruction | [MRIcroGL](https://www.nitrc.org/projects/mricrogl) and Freeview |
| `coregistrationHCP` | functional image against the surfaces, standard space | Connectome Workbench (`wb_view`) |
| `checkSFC` | maps of functional connectivity | Connectome Workbench (`wb_view`) |

`anatomy` uses 1 to 3. The other modules use 0 to 3: complete failure, severe flaw, slight flaw, no visible flaw. In the project for Linux, a few items already have a rating by `rater1`, as examples. The result association `anat` brings the three ratings of a T1 image to the functional image of the same subject.

The list, the modules and the rating items are the same on the three systems; only the commands and the locations of the programs differ. The paths to the data follow the project, nothing has to be changed.

| Constant | Linux | macOS | Windows |
|---|---|---|---|
| `mricrogl_dir` | `/opt/MRIcroGL/MRIcroGL` | `/Applications/MRIcroGL.app/Contents/MacOS/MRIcroGL` | `C:/MRIcroGL/MRIcroGL.exe` |
| `wb_view` | – | – | `C:/workbench/bin_windows64/wb_view.exe` |
| `wsl_data_dir` | – | – | this folder as WSL sees it, such as `/mnt/c/ISYB` |

On Linux and macOS, `freeview` and `wb_view` must run in a terminal. On Windows, Freeview runs in WSL.

`coregistrationHCP` writes a scene file into `HCP_DIR/<subject>/MNINonLinear/Results/rest/`, so this folder must be writable. Ratings go to `RatingFiles/` in the project. The modules use the rater name `rater1`; replace it with your own.

## More ways to open images

The projects `easyqc_viewers_linux`, `easyqc_viewers_mac` and `easyqc_viewers_windows` hold every command of [chapter 6 of the EasyQC documentation](https://github.com/chongjing-luo/easyqc/blob/main/docs/manual/en/06-viewers.md) as a module: Freeview, wb_view, FSLeyes, ITK-SNAP, MRIcroGL, mrview, Surf Ice, DSI Studio, scripts, folders, pictures and web pages. Import the one for your system, check its constants, and copy the commands that you need into your own project.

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

The images, the standard surfaces, the streamlines and the scripts have different owners. Read [DATA_TERMS.md](DATA_TERMS.md) before you use or share them. When you use the images, please cite:

> Gao, P., Dong, H.-M., Liu, S.-M., et al. (2022). A Chinese multi-modal neuroimaging data release for increasing diversity of human brain mapping. *Scientific Data*, 9, 286. https://doi.org/10.1038/s41597-022-01413-3

## 中文

五名被试（`001`–`005`），每人一个 T1 像和一个静息态功能像，带着三个流程的结果、处理用的脚本，以及 Linux、macOS、Windows 各一套配好的 EasyQC 项目。

**下载：**[EasyQC-ISYB.zip](https://github.com/chongjing-luo/easyqc-isyb/releases/latest)（约 870 MB）。GitHub 仓库里只有小文件：本页、项目、`viewer_examples` 和脚本；影像在每个版本的压缩包里。各文件夹是什么，见上面的树。

1. 安装 [EasyQC](https://github.com/chongjing-luo/easyqc) 1.5.0 或更新的版本，把这个文件夹解压到任意位置，路径里不要有空格。项目和数据要放在一起。
2. 在 EasyQC 里点“项目管理 › 导入项目”，选自己系统的 `easyqc_ISYB_linux`、`easyqc_ISYB_mac` 或 `easyqc_ISYB_windows`，再点“打开项目”。
3. 在“常量设置”里核对软件的位置，见上面的表。没装的软件不用管。
4. 到“质控模块”，启动一个你装了对应软件的模块：

| 模块 | 检查什么 | 软件 |
|---|---|---|
| `anatomy` | 只打开 T1 原图，适合熟悉操作 | Freeview |
| `anatprep` | 头动、颅骨剥离、皮层重建 | MRIcroGL 和 Freeview |
| `coregistrationHCP` | 标准空间里功能像和皮层面的配准 | wb_view |
| `checkSFC` | 功能连接图的质量 | wb_view |

`anatomy` 用 1–3 分，其他模块用 0–3 分：完全失败、严重瑕疵、轻微瑕疵、未见瑕疵。Linux 的项目里少数条目已有 `rater1` 的评分，作为示例。结果关联 `anat` 把结构像的三项评分带到同一名被试的功能像上。

三个系统的名单、模块和评分项相同，只有命令和软件的位置不同。数据路径跟着项目走，不用改。Linux 和 macOS 上，`freeview`、`wb_view` 要能在终端里运行；Windows 上 Freeview 在 WSL 里运行，常量 `wsl_data_dir` 填这个文件夹在 WSL 里的路径，如 `/mnt/c/ISYB`。

`coregistrationHCP` 会在 `HCP_DIR/<被试>/MNINonLinear/Results/rest/` 里写一个场景文件，所以这个文件夹要能写。评分保存在项目的 `RatingFiles/` 里。模块的质控员是 `rater1`，换成你自己的名字。

`easyqc_viewers_linux`、`easyqc_viewers_mac`、`easyqc_viewers_windows` 把[说明书第 6 章](https://github.com/chongjing-luo/easyqc/blob/main/docs/manual/zh-CN/06-viewers.md)的每条命令都做成了一个模块，共 36 个：Freeview、wb_view、FSLeyes、ITK-SNAP、MRIcroGL、mrview、Surf Ice、DSI Studio，以及脚本、文件夹、图片和网页。导入自己系统的那个，核对常量后就能试，需要的命令复制到自己的项目里。

`scripts/` 是处理这批数据的代码，用 EasyQC 时不需要。顺序见上面的表：整理成 CCS 目录 → 结构像 → 功能像 → 标准空间 → 功能连接。请在数据的副本上运行，不要直接在这个文件夹里跑；每个脚本开头写着需要的软件。这个包只留了 EasyQC 模块要打开的文件，所以 `calSFC.m` 要先跑完前面几步才有输入。`ccs_01` 到 `ccs_05` 和 `ccs_core_fast4corr.m` 来自左西年等人的 [CCS](https://github.com/zuoxinian/CCS)，部分有修改，使用时请注明。

影像、标准表面、纤维束和脚本各有来源，使用或转发前请看 [DATA_TERMS.md](DATA_TERMS.md)。使用影像时请引用上面的 Gao et al. (2022)。

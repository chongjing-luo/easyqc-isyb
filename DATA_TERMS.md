# Sources and terms / 来源和使用条款

| Folder | Source | Terms |
|---|---|---|
| `BIDS/` | [I See your Brains (ISYB)](https://doi.org/10.11922/sciencedb.00740), five participants. Faces are removed, participants are renumbered. | The terms of ISYB apply. Cite Gao et al. (2022), https://doi.org/10.1038/s41597-022-01413-3 |
| `SUBJECTS_DIR/`, `CCS_DIR/`, `HCP_DIR/`, `SFC/` | Results computed from these images | As for `BIDS/` |
| `surfmodels/` | S1200 group-average surfaces of the WU-Minn Human Connectome Project (principal investigators David Van Essen and Kamil Ugurbil, grant 1U54MH091657) | [WU-Minn HCP Open Access Data Use Terms](https://www.humanconnectome.org/study/hcp-young-adult/document/wu-minn-hcp-consortium-open-access-data-use-terms). The surfaces may only be passed on under the same terms, and publications that use them must acknowledge the HCP. |
| `viewer_examples/tracts/` | Three bundles of the [HCP1065 atlas](https://doi.org/10.1038/s41467-022-32595-4) (Yeh, 2022), converted to `.tck`; the corpus callosum holds half of its streamlines | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/): name the source and pass them on under the same licence |
| `viewer_examples/reports/` | Pictures and web pages made from these images | As for `BIDS/` |
| `easyqc_ISYB_…/`, `easyqc_viewers_…/` | Example projects made with [EasyQC](https://github.com/chongjing-luo/easyqc) | MIT License, as EasyQC |
| `scripts/` | Partly taken from the [Connectome Computation System](https://github.com/zuoxinian/CCS), some files modified | GNU General Public License, version 2, see `scripts/LICENSE` |

Do not try to identify the participants.

## 中文

- `BIDS/` 取自 [ISYB](https://doi.org/10.11922/sciencedb.00740) 的五名被试，已去除面部并重新编号；其他结果文件夹由这些影像计算得到。使用时遵守 ISYB 的条款，并引用 Gao et al. (2022)。
- `surfmodels/` 是人类连接组计划（HCP）的 S1200 组平均表面，只能按同样的 HCP 开放数据条款转发；使用它的论文要致谢 HCP。
- `viewer_examples/tracts/` 是 HCP1065 图谱（Yeh, 2022）里的三束纤维，转成了 `.tck`，胼胝体只取了一半的纤维。许可为 CC BY-SA 4.0：注明来源，按同样的许可转发。`viewer_examples/reports/` 由这些影像生成，条款同 `BIDS/`。
- `easyqc_ISYB_…/` 和 `easyqc_viewers_…/` 是用 EasyQC 做的示例项目，和 EasyQC 一样用 MIT 许可。
- `scripts/` 部分取自 CCS，有的文件做过修改，按 GPL 第 2 版发布，全文见 `scripts/LICENSE`。
- 不要尝试识别被试的身份。

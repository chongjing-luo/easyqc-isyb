#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================
# 项目:   EasyQC 示例数据 ISYB
# 作者:   Chongjing Luo
# 依赖:   ccs_02_epi_sform2t1w.py 的输出(sform已改写的EPI)
# 功能:   位姿快检: 取EPI第一个体积, 按affine重采样到T1w网格,
#         与脑掩模计算Dice; 低于阈值退出码1 (供bash判断)
# 用法:   python3 ccs_02_epi_sform_qc.py <in_sform_epi.nii.gz> <t1w.nii.gz> <brainmask.nii.gz> [min_dice=0.85]
# ============================================================
import sys
import numpy as np
import nibabel as nib
from nilearn.image import resample_to_img
from scipy.ndimage import binary_fill_holes


def main():
    in_epi, t1w_ref, t1w_mask = sys.argv[1:4]
    min_dice = float(sys.argv[4]) if len(sys.argv) > 4 else 0.85

    img = nib.load(in_epi)
    first = img.slicer[..., 0] if len(img.shape) > 3 else img
    sf = resample_to_img(first, nib.load(t1w_ref), force_resample=True)
    d = np.asanyarray(sf.dataobj).astype(float)
    t1 = np.asanyarray(nib.load(t1w_mask).dataobj) > 0
    if not (d > 0).any():
        print("Dice=0.000 (EPI全零)")
        sys.exit(1)
    thr = np.percentile(d[d > 0], 55)
    m_epi = binary_fill_holes(d > thr)
    inter = np.logical_and(m_epi, t1).sum()
    dice = 2.0 * inter / (m_epi.sum() + t1.sum())
    print("Dice=%.3f" % dice)
    sys.exit(0 if dice > min_dice else 1)


if __name__ == "__main__":
    main()

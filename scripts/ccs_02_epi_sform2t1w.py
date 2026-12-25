#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================
# 项目:   EasyQC 示例数据 ISYB
# 作者:   Chongjing Luo
# 依赖:   FSL矩阵 (rest01/reg/flirt.mtx 经 M_hdr 级联到 ciftify T1 的 FSL 矩阵)
# 功能:   将EPI的nifti头(sform/qform)改写为"已位于T1w空间"的位姿,
#         体数据保持原生网格不变(不重采样), 供 ciftify_subject_fmri --T1w-anat 使用
# 用法:   python3 ccs_02_epi_sform2t1w.py <in_epi.nii.gz> <t1w_ref.nii.gz> <mat_EPI2t1w.mat> <out_epi.nii.gz>
# 原理:   FSL矩阵 M 将 src的FSL坐标 映射到 ref的FSL坐标;
#         新的体素->世界映射 A_new = A_ref @ inv(F_ref) @ M @ F_src  (F=vox2fsl)
# ============================================================
import sys
import numpy as np
import nibabel as nib


def vox2fsl(img):
    """FSL坐标 = 体素坐标*pixdim, 当affine行列式>0时x轴翻转 (FSL约定)"""
    zooms = np.array(img.header.get_zooms()[:3], dtype=float)
    F = np.diag(np.concatenate([zooms, [1.0]]))
    if np.linalg.det(img.affine[:3, :3]) > 0:
        flip = np.eye(4)
        flip[0, 0] = -1.0
        flip[0, 3] = (img.shape[0] - 1) * zooms[0]
        F = flip @ F
    return F


def read_fsl_mat(path):
    return np.loadtxt(path)


def main():
    in_epi, t1w_ref, fsl_mat, out_epi = sys.argv[1:5]
    src = nib.load(in_epi)
    ref = nib.load(t1w_ref)
    M = read_fsl_mat(fsl_mat)

    F_src = vox2fsl(src)
    F_ref = vox2fsl(ref)
    A_ref = ref.affine

    A_new = A_ref @ np.linalg.inv(F_ref) @ M @ F_src

    # 体数据不变, 仅改写仿射
    data = np.asanyarray(src.dataobj)
    out = nib.Nifti1Image(data, A_new, header=src.header)
    out.set_sform(A_new, code=1)   # scanner anat
    out.set_qform(A_new, code=1)
    nib.save(out, out_epi)
    print("sform2t1w done:", out_epi)
    print("A_new =\n", np.round(A_new, 3))


if __name__ == "__main__":
    main()

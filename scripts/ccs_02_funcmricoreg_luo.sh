#!/usr/bin/env bash

##########################################################################################################################
## CCS SCRIPT TO DO EPI->T1 COREGISTRATION WITH mri_coreg (MUTUAL INFORMATION, 6-DOF)
##
## 使用场景: ccs_02_funcbbregister_luo.sh 的 BBR 失败(灰白质对比度极性异常, mincost>0.6)时,
##           用互信息配准重建 EPI->T1 位姿。接口与 ccs_02_funcbbregister_luo.sh 对齐,
##           输出同名文件(bbregister.dof6.dat / flirt.mtx), 可直接接入流水线后续步骤。
##
## Written by Chongjing Luo. Oct 29, 2026.
##########################################################################################################################

## subject
subject=$1
## analysisdir
dir=$2
## name of functional directory
func_dir_name=$3
## name of the resting-state scan
rest=$4
## name of target average subject (仅为接口对齐, 本脚本不使用)
fsaverage=$5
## FreeSurfer SUBJECTS_DIR
SUBJECTS_DIR=$6
## name of anat directory
subject_dir=$7
## reference image for coregistration (fullpath)
ref_epi=$8
## directory setup
func_dir=${dir}/${subject}/${func_dir_name}
func_reg_dir=${func_dir}/reg

if [ $# -lt 7 ];
then
        echo -e "\033[47;35m Usage: $0 subject analysis_dir func_dir_name rest_name fsaverage SUBJECTS_DIR subject_dir \033[0m"
        exit
fi

echo ---------------------------------------------------------------
echo !!!!!!!!!!!!!!!! RUNNING FUNCTIONAL MRICOREG !!!!!!!!!!!!!!!!
echo ---------------------------------------------------------------

if [ -f ${SUBJECTS_DIR}/${subject_dir}/scripts/recon-all.done ]
then
	## 1. mov 选择: 与 ccs_02_funcbbregister_luo.sh 相同
	if [ ! -e ${func_reg_dir}/fixed_by_mricoreg.note ]
	then
		mkdir -p ${func_reg_dir} ; cd ${func_reg_dir}
		if [ $# -lt 8 ];
		then
		    mov=${func_dir}/example_func_brain.nii.gz
			echo "*** mov: ${mov}"
		else
		    flirt -dof 6 -ref ${ref_epi} -in ${func_dir}/example_func_brain.nii.gz -out example_func2ref_brain.nii.gz -omat example_func2ref.mat
		    convert_xfm -omat ref2example_func.mat -inverse example_func2ref.mat
		    flirt -in ${ref_epi} -ref ${func_dir}/example_func_brain.nii.gz -applyxfm -init ref2example_func.mat -out ref2example_func_brain.nii.gz
		    mov=${func_reg_dir}/ref2example_func_brain.nii.gz
			echo "*** mov: ${mov}, self-defined ref_epi: ${ref_epi}"
		fi

		## 2. mri_coreg 互信息 6-DOF 配准 (不依赖灰白质对比度极性)
		mri_coreg --mov ${mov} --targ ${SUBJECTS_DIR}/${subject_dir}/mri/norm.mgz \
			--lta mricoreg.lta --dof 6 --threads 4

		## 3. 转成流水线同名文件
		lta_convert --inlta mricoreg.lta --outreg bbregister.dof6.dat --outfsl flirt.mtx
		# 断言转换成功: 若dat/flirt.mtx未生成则中止,
		# 防止后续 ccs_02_funcbbregister_luo.sh 因 dat 缺失而重跑原版BBR
		if [ ! -s bbregister.dof6.dat ] || [ ! -s flirt.mtx ]; then
			echo "[ERROR] lta_convert 未生成 bbregister.dof6.dat/flirt.mtx (mri_coreg可能未写出lta), 中止"
			exit 1
		fi
		# subject 字段改为被试名 (lta_convert 写出为 unknown; 不影响几何, mri_vol2surf 需要)
		sed -i "1s/.*/${subject_dir}/" bbregister.dof6.dat
		echo "reg fixed by mri_coreg | $(date '+%Y-%m-%d %H:%M:%S') | mov=${mov}" > fixed_by_mricoreg.note
		echo "[INFO] 新位姿: ${func_reg_dir}/bbregister.dof6.dat + flirt.mtx"
	else
		echo "[SKIP] ${func_reg_dir}/fixed_by_mricoreg.note 已存在, 跳过配准重建"
	fi

else
       	echo "Please run recon-all for this subject first!"
fi


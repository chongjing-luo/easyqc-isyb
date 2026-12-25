#!/usr/bin/env bash
# ============================================================
# 项目:     EasyQC 示例数据 ISYB
# 文件名:   ccs_prep_all_01_anat.sh
# 功能:     结构像预处理与 FreeSurfer 重建：T1 重定向、裁剪、SANLM 去噪，lifespanstrip 脑掩膜，
#           recon-all（autorecon1 之后把 brainmask 换成 lifespanstrip 的掩膜，再跑 autorecon2/3），
#           分割掩膜，FLIRT + FNIRT 配准到 MNI。会话有多个 anat 夹时，每个夹各做一次 recon-all
# 输入:     CCS_DIR/<会话>/anat<NN>/T1.nii.gz
# 输出:     CCS_DIR/<会话>/anat<NN>/ 下的 T1_ro、T1_crop、T1_crop_sanlm、T1_crop_sanlm_pre_mask、segment/、reg/
#           SUBJECTS_DIR/<会话> 或 <会话>_r<NN>（FreeSurfer 夹）
#           CCS_DIR/all_anat.list；SUBJECTS_DIR/subjects_*.list
# 数据依赖: ccs_pre_bids2ccs.py（T1.nii.gz）
# 代码依赖: FreeSurfer（recon-all、mri_convert、mri_binarize）；FSL（robustfov、flirt、fnirt、fslmaths 等）；
#           AFNI（3dresample）；MATLAB（cat_vol_sanlm）；docker 镜像 limeiw/lifespanstrip:v2.0.1；perl
#   说明: "FreeSurfer 夹已存在就跳过"和不检查 recon-all 退出状态是有意的设计：跑不完的视作失败，要重跑就删夹重跑
# ============================================================

set -euo pipefail

# ====== 1 参数设置 ======
show_help() {
  echo "Usage: $0 /path/to/ccs_dir [OPTIONS]"
  echo
  echo "Options:"
  echo "  --subjects sub1,sub2    指定要处理的被试列表（逗号分隔）"
  echo "  --prefix prefix         指定被试文件夹前缀"
  echo "  --subjects_dir dir      指定FreeSurfer的SUBJECTS_DIR"
  echo "  --max_jobs_pre num      预处理的最大并行作业数（默认：40）"
  echo "  --max_jobs num          FreeSurfer的最大并行作业数（默认：40）"
  echo "  --max_jobs_post num     postfreesufer的最大并行作业数（默认：40）"
  echo
  echo "Example:"
  echo "  $0 /data/ccs_dir --subjects sub-001,sub-002 --subjects_dir /data/freesurfer"
}

if [ $# -lt 1 ]; then
  echo -e "\033[47;31m ERROR: Must provide CCS_DIR as the first argument. \033[0m"
  echo "Usage: $0 /path/to/ccs_dir [--subjects sub1,sub2] [--prefix prefix] [--subjects_dir /path/to/fsdir]"
  show_help
  exit 1
fi

CCS_DIR="$1"
shift

# 被试夹前缀；留空不过滤
prefix=""
# 逗号或空格分隔的被试列表；留空则处理 CCS_DIR 下的全部会话
subjects=""
# FreeSurfer 的 SUBJECTS_DIR；留空则不做 recon-all
SUBJECTS_DIR=""
max_jobs_pre=40
max_jobs_fs=40
max_jobs_post=40

# --- 命令行参数 ---
while [[ $# -gt 0 ]]; do
  # 选项后面缺少值时 shift 2 失败而参数不动，会在这里死循环
  if [ $# -lt 2 ]; then
    echo -e "\033[47;31m ERROR: Missing value for option: $1 \033[0m"
    exit 1
  fi
  case "$1" in
    --subjects) subjects="$2"; shift 2;;
    --prefix) prefix="$2"; shift 2;;
    --subjects_dir) SUBJECTS_DIR="$2"; shift 2;;
    --max_jobs_pre) max_jobs_pre="$2"; shift 2;;
    --max_jobs) max_jobs_fs="$2"; shift 2;;
    --max_jobs_post) max_jobs_post="$2"; shift 2;;
    *) echo -e "\033[47;31m Unknown parameter: $1 \033[0m"; exit 1;;
  esac
done

# ====== 2 主逻辑 ======
# --- 提取被试列表 ---
# 没指定 subjects 时：会话夹下 anat* 夹多于 1 个的，每个夹各列一项；否则只列会话
if [ -z "${subjects}" ]; then
  mapfile -t tmp_subjects < <(find "${CCS_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \;)
  all_subjects=()
  for sub in "${tmp_subjects[@]}"; do
    mapfile -t anat_dirs < <(find "${CCS_DIR}/${sub}" -maxdepth 1 -type d -name 'anat*')
    if [ "${#anat_dirs[@]}" -gt 1 ]; then
      for anat_dir in "${anat_dirs[@]}"; do
        all_subjects+=("${sub}/$(basename "${anat_dir}")")
      done
    else
      all_subjects+=("${sub}")
    fi
  done
  # 数组为空时 printf 仍会输出一个空行，mapfile 会读成一个空字符串元素；只有非空才排序
  if [ "${#all_subjects[@]}" -gt 0 ]; then
    mapfile -t all_subjects < <(printf "%s\n" "${all_subjects[@]}" | sort -V)
  fi
  printf "%s\n" "${all_subjects[@]}" > "${CCS_DIR}/all_anat.list"
else
  IFS=', ' read -r -a all_subjects <<< "${subjects}"
fi

# --- 按 prefix 过滤 ---
filtered_subjects=()
for sub in "${all_subjects[@]}"; do
  if [ -n "${prefix}" ]; then
    [[ "${sub}" == "${prefix}"* ]] && filtered_subjects+=("${sub}")
  else
    filtered_subjects+=("${sub}")
  fi
done
if [ "${#filtered_subjects[@]}" -gt 0 ]; then
  mapfile -t filtered_subjects < <(printf "%s\n" "${filtered_subjects[@]}" | sort -V)
fi

if [ "${#filtered_subjects[@]}" -eq 0 ]; then
  echo -e "\033[47;31m ERROR: No subjects found. \033[0m"
  exit 1
fi

if [ "${#filtered_subjects[@]}" -lt "${max_jobs_pre}" ]; then max_jobs_pre=${#filtered_subjects[@]}; fi

# 下面是真正跑处理的部分。各步失败不拦截：原来就是"一步失败继续下一步"，跑不完的视作失败、删夹重跑；
# 子脚本和工具的退出状态不逐一核实，不让 -e 把整批停掉。这里关掉 -e，保留 -u 和 pipefail
set +e

wait_for_jobs_pre() {
  while true; do
    num_jobs=$(jobs -rp | wc -l)
    [ "${num_jobs}" -lt "${max_jobs_pre}" ] && break
    sleep 2
  done
}

# --- T1 预处理：重定向、裁剪、SANLM 去噪；每个夹做完把自己的相对路径写进 anat_list.txt ---
# 上次在预处理阶段中途被杀会留下旧的 anat_list.txt，不清的话旧条目会被带进后面的阶段
rm -f "${CCS_DIR}/anat_list.txt"
for subject in "${filtered_subjects[@]}"; do
  echo -e "\n\033[1;34m==== Processing subject: ${subject} ====\033[0m"
  # 条目带 / 的是指定的 anat 夹，否则取该会话下全部 anat* 夹
  if [[ "${subject}" == *"/"* ]]; then
    anat_dirs=("${CCS_DIR}/${subject}")
  else
    mapfile -t anat_dirs < <(find "${CCS_DIR}/${subject}" -maxdepth 1 -type d -name 'anat*')
  fi

  for anat_dir in "${anat_dirs[@]}"; do
    (
      echo "Processing directory: ${anat_dir}"
      t1_image="${anat_dir}/T1.nii.gz"
      if [ ! -f "${t1_image}" ]; then
        echo "T1 image not found: ${t1_image}"
        exit 0
      fi

      cd "${anat_dir}" || exit

      [ ! -f T1_ro.nii.gz ] && 3dresample -orient RPI -inset T1.nii.gz -prefix T1_ro.nii.gz
      [ ! -f T1_crop.nii.gz ] && robustfov -i T1_ro -r T1_crop

      if [ ! -f T1_crop_sanlm.nii.gz ]; then
        echo ">>> Denoising image with SANLM"
        mkdir -p denoise
        mri_convert -i T1_crop.nii.gz -o denoise/T1_crop.nii
        matlab -nodesktop -nosplash -nojvm -r "data='${anat_dir}/denoise/T1_crop.nii';cat_vol_sanlm(struct('data',data));quit"
        mri_convert -i denoise/sanlm_T1_crop.nii -o T1_crop_sanlm.nii.gz
        rm -rf denoise
      fi

      # tmp_dir 是 anat_dir 去掉 CCS_DIR 前缀后的相对路径
      tmp_dir=$(echo "${anat_dir}" | sed "s|^${CCS_DIR}/||")
      echo "${tmp_dir}" >> "${CCS_DIR}/anat_list.txt"
    ) &
    wait_for_jobs_pre
  done
done
wait

if [ ! -f "${CCS_DIR}/anat_list.txt" ]; then
  echo -e "\033[47;31m ERROR: 没有任何 anat 夹完成预处理（anat_list.txt 不存在）。 \033[0m"
  exit 1
fi
mapfile -t anat_list < "${CCS_DIR}/anat_list.txt"
rm -f "${CCS_DIR}/anat_list.txt"
echo -e "\n\033[1;32m>>> All pre-processing jobs finished!\033[0m"

# --- 排序、去重 ---
# 同一个 anat 夹出现两次，会在 FreeSurfer 和 post 阶段被并行跑两遍
if [ "${#anat_list[@]}" -gt 0 ]; then
  mapfile -t anat_list < <(printf "%s\n" "${anat_list[@]}" | sort -uV)
fi

# --- lifespanstrip 脑掩膜（串行，docker） ---
for anat_dir in "${anat_list[@]}"; do
  echo -e "\n\033[1;34m==== Processing subject: ${anat_dir} ====\033[0m"
  anat_dir="${CCS_DIR}/${anat_dir}"
  cd "${anat_dir}" || exit
  if [ ! -f T1_crop_sanlm_pre_mask.nii.gz ]; then
    echo ">>> Generating brain mask with lifespanstrip for ${anat_dir}"
    tmp_bids="${anat_dir}/tmp_bids"
    mkdir -p "${tmp_bids}/sub-01/anat"
    cp T1_crop_sanlm.nii.gz "${tmp_bids}/sub-01/anat/sub-01_T1w.nii.gz"
    docker run --gpus all -u "$(id -u):$(id -g)" -v "${tmp_bids}:/app/data" limeiw/lifespanstrip:v2.0.1 --bids_root .
    cp "${tmp_bids}/sub-01/anat/sub-01_T1w-brainmask.nii.gz" T1_crop_sanlm_pre_mask.nii.gz
    rm -rf "${tmp_bids}"
  fi
done

# --- FreeSurfer 重建 ---
if [ -n "${SUBJECTS_DIR}" ]; then
  # recon-all -s 按环境变量 SUBJECTS_DIR 找被试夹；脚本变量不导出的话，它用的是 shell 里原来的值
  export SUBJECTS_DIR

  if [ "${#anat_list[@]}" -lt "${max_jobs_fs}" ]; then max_jobs_fs=${#anat_list[@]}; fi

  wait_for_jobs_fs() {
    while true; do
      num_jobs=$(jobs -rp | wc -l)
      [ "${num_jobs}" -lt "${max_jobs_fs}" ] && break
      sleep 2
    done
  }
  printf "%s\n" "${anat_list[@]}" > "${SUBJECTS_DIR}/subjects_unprocessed.list"

  echo -e "\n\033[1;32m>>> Starting FreeSurfer recon-all for all subjects...\033[0m"

  for tmp_anat_dir in "${anat_list[@]}"; do
    (
      anat_base=$(basename "${tmp_anat_dir}")
      subject=$(dirname "${tmp_anat_dir}")

      # 会话夹下 anat* 夹多于 1 个时，FreeSurfer 夹名是 <会话>_r<anat 后的数字>，否则就是 <会话>
      num=$(echo "${anat_base}" | perl -ne 'print "$1\n" if /anat(\d+)/')
      mapfile -t list_anat_dir < <(find "${CCS_DIR}/${subject}" -maxdepth 1 -type d -name 'anat*')
      if [ "${#list_anat_dir[@]}" -gt 1 ]; then
        subject_dir="${subject}_r${num}"
      else
        subject_dir="${subject}"
      fi

      anat_dir="${CCS_DIR}/${tmp_anat_dir}"
      # 已有夹就跳过（有意的设计：跑不完的视作失败，要重跑就先删夹）
      if [ -d "${SUBJECTS_DIR}/${subject_dir}" ]; then
        echo "Subject ${subject_dir} already exists, skipping..."
        exit 0
      fi

      # 名单：从未处理移到处理中
      (
        flock 200
        echo "${tmp_anat_dir}" >> "${SUBJECTS_DIR}/subjects_processing.list"
        grep -Fxv "${tmp_anat_dir}" "${SUBJECTS_DIR}/subjects_unprocessed.list" > "${SUBJECTS_DIR}/.tmp_unprocessed"
        mv "${SUBJECTS_DIR}/.tmp_unprocessed" "${SUBJECTS_DIR}/subjects_unprocessed.list"
      ) 200>"${SUBJECTS_DIR}/.list_lock"

      echo ">>> [$$] Processing: ${subject_dir} from ${anat_dir}"

      mkdir -p "${SUBJECTS_DIR}/${subject_dir}/mri/orig"
      mri_convert -i "${anat_dir}/T1_crop_sanlm.nii.gz" -o "${SUBJECTS_DIR}/${subject_dir}/mri/orig/001.mgz"

      recon-all -s "${subject_dir}" -autorecon1 -gcut -parallel

      echo ">>> [$$] Replacing brainmask.mgz with deep_bet"
      mri_convert "${SUBJECTS_DIR}/${subject_dir}/mri/T1.mgz" "${SUBJECTS_DIR}/${subject_dir}/mri/T1.nii.gz"
      3dresample -master "${SUBJECTS_DIR}/${subject_dir}/mri/T1.nii.gz" -inset "${anat_dir}/T1_crop_sanlm_pre_mask.nii.gz" \
        -prefix "${SUBJECTS_DIR}/${subject_dir}/mri/mask.nii.gz"

      fslmaths "${SUBJECTS_DIR}/${subject_dir}/mri/T1.nii.gz" -mas "${SUBJECTS_DIR}/${subject_dir}/mri/mask.nii.gz" \
        "${SUBJECTS_DIR}/${subject_dir}/mri/brainmask.nii.gz"

      # 用 lifespanstrip 的掩膜替换 FreeSurfer 自己的 brainmask：先把原来的挪走，再写入我们的。
      # 顺序不能反——掩膜生成失败时 brainmask.mgz 会缺失，后面的 autorecon2/3 直接报错，不会退回 FreeSurfer 的掩膜
      mv "${SUBJECTS_DIR}/${subject_dir}/mri/brainmask.mgz" "${SUBJECTS_DIR}/${subject_dir}/mri/brainmask.fsinit.mgz"
      mri_convert -i "${SUBJECTS_DIR}/${subject_dir}/mri/brainmask.nii.gz" -o "${SUBJECTS_DIR}/${subject_dir}/mri/brainmask.mgz"

      recon-all -s "${subject_dir}" -autorecon2 -autorecon3 -parallel

      mkdir -p "${anat_dir}/segment/"
      mri_binarize --i "${SUBJECTS_DIR}/${subject_dir}/mri/aseg.mgz" \
        --o "${anat_dir}/segment/segment_wm.nii.gz" \
        --match 2 41 7 46 251 252 253 254 255 --erode 1

      mri_binarize --i "${SUBJECTS_DIR}/${subject_dir}/mri/aseg.mgz" \
        --o "${anat_dir}/segment/segment_csf.nii.gz" \
        --match 4 5 43 44 31 63 --erode 1

      echo ">>> [$$] Finished ${subject_dir}"

      # 名单：从处理中移到已完成
      (
        flock 200
        grep -Fxv "${tmp_anat_dir}" "${SUBJECTS_DIR}/subjects_processing.list" > "${SUBJECTS_DIR}/.tmp_processing"
        mv "${SUBJECTS_DIR}/.tmp_processing" "${SUBJECTS_DIR}/subjects_processing.list"
        echo "${tmp_anat_dir}" >> "${SUBJECTS_DIR}/subjects_done.list"
      ) 200>"${SUBJECTS_DIR}/.list_lock"
    ) &
    wait_for_jobs_fs
  done
  wait
  echo -e "\n\033[1;32m>>> All FreeSurfer jobs finished!\033[0m"
fi

# --- post-FreeSurfer：导出分割掩膜，FLIRT + FNIRT 配准到 MNI ---
if [ "${max_jobs_post}" -gt 0 ]; then
  wait_for_jobs_post() {
    while true; do
      num_jobs=$(jobs -rp | wc -l)
      [ "${num_jobs}" -lt "${max_jobs_post}" ] && break
      sleep 2
    done
  }

  for tmp_anat_dir in "${anat_list[@]}"; do
    (
      echo ">>> [$$] Processing: ${tmp_anat_dir}"

      anat_base=$(basename "${tmp_anat_dir}")
      subject=$(dirname "${tmp_anat_dir}")

      # 与 FreeSurfer 阶段同一条命名规则
      num=$(echo "${anat_base}" | grep -o '[0-9]\+' | head -n1)
      mapfile -t list_anat_dir < <(find "${CCS_DIR}/${subject}" -maxdepth 1 -type d -name 'anat*')
      [ "${#list_anat_dir[@]}" -gt 1 ] && subject="${subject}_r${num}"

      anat_dir="${CCS_DIR}/${tmp_anat_dir}"
      reg_dir="${anat_dir}/reg"
      seg_dir="${anat_dir}/segment"
      mkdir -p "${reg_dir}" "${seg_dir}"

      # recon-all 实际用的输入（mri/orig.mgz）和脑掩膜各导出一份 nifti
      if [ ! -f "${anat_dir}/T1_crop_sanlm_fs.nii.gz" ]; then
        mri_convert -it mgz "${SUBJECTS_DIR}/${subject}/mri/orig.mgz" -ot nii "${anat_dir}/T1_crop_sanlm_fs.nii.gz"
      fi
      if [ ! -f "${seg_dir}/brainmask.nii.gz" ]; then
        mri_convert -it mgz "${SUBJECTS_DIR}/${subject}/mri/brainmask.mgz" -ot nii "${seg_dir}/brainmask.nii.gz"
      fi

      # 1. 准备结构像。brainmask 里手动编辑过的体素值被记为 1，用阈值把它们清掉
      if [ -f "${reg_dir}/highres_head.nii.gz" ]; then
        rm -v "${reg_dir}/highres_head.nii.gz"
      fi
      mv "${anat_dir}/T1_crop_sanlm_fs.nii.gz" "${reg_dir}/highres_head.nii.gz"
      fslmaths "${seg_dir}/brainmask.nii.gz" -thr 2 "${seg_dir}/brainmask.nii.gz"
      fslmaths "${reg_dir}/highres_head.nii.gz" -mas "${seg_dir}/brainmask.nii.gz" "${reg_dir}/highres.nii.gz"

      cd "${reg_dir}"

      # 2. FLIRT T1 → MNI（recon-all 里 FreeSurfer 自己也配过一套，这里另做一套 FSL 的）
      standard_head="${FSLDIR}/data/standard/MNI152_T1_2mm.nii.gz"
      standard="${FSLDIR}/data/standard/MNI152_T1_2mm_brain.nii.gz"
      standard_mask="${FSLDIR}/data/standard/MNI152_T1_2mm_brain_mask_dil.nii.gz"
      echo "########################## Performing FLIRT T1 -> STANDARD #################################"
      fslreorient2std highres.nii.gz highres_rpi.nii.gz
      # highres_head_rpi 目前没用到，留作以后用
      fslreorient2std highres_head.nii.gz highres_head_rpi.nii.gz
      flirt -ref "${standard}" -in highres_rpi -out highres_rpi2standard -omat highres_rpi2standard.mat \
        -cost corratio -searchcost corratio -dof 12 -interp trilinear

      # 3. standard → highres 的变换矩阵
      fslreorient2std highres.nii.gz > reorient2rpi.mat
      convert_xfm -omat highres2standard.mat -concat highres_rpi2standard.mat reorient2rpi.mat
      convert_xfm -inverse -omat standard2highres.mat highres2standard.mat

      # 4. FNIRT。有警告（warnings.fnirt 非空）时改用 20 mm 的粗分辨率重算一次
      echo "########################## Performing nolinear registration ... #################################"
      fnirt --in=highres_head --aff=highres2standard.mat --cout=highres2standard_warp --iout=fnirt_highres2standard \
        --jout=highres2standard_jac --config=T1_2_MNI152_2mm --ref="${standard_head}" --refmask="${standard_mask}" \
        --warpres=10,10,10 > warnings.fnirt
      if [ -s "${reg_dir}/warnings.fnirt" ]; then
        mv fnirt_highres2standard.nii.gz fnirt_highres2standard_wres10.nii.gz
        fnirt --in=highres_head --aff=highres2standard.mat --cout=highres2standard_warp --iout=fnirt_highres2standard \
          --jout=highres2standard_jac --config=T1_2_MNI152_2mm --ref="${standard_head}" --refmask="${standard_mask}" \
          --warpres=20,20,20
      else
        rm -v warnings.fnirt
      fi

      echo ">>> [$$] Finished ${tmp_anat_dir}"
    ) &
    wait_for_jobs_post
  done
  wait
fi

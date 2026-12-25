#!/usr/bin/env bash
# ============================================================
# 项目:     EasyQC 示例数据 ISYB
# 文件名:   ccs_prep_all_02_func.sh
# 功能:     对 CCS 里指定的 rest 做功能像预处理：预处理、bbregister 配准到配对的 FreeSurfer 夹、
#           经结构像配准送到 MNI、分割、AROMA、去噪、去趋势/平滑/投影到 fsaverage（可选去全局信号）。
#           每个 rest 和哪个结构像配对的规则见文件末尾
# 输入:     CCS_DIR/<会话>/rest<NN>/rest.nii.gz（ccs_pre_bids2ccs.py 从 BIDS 复制的功能像）
#           CCS_DIR/<会话>/anat<NN>/reg、segment 和 SUBJECTS_DIR 下 recon-all 完成的 FreeSurfer 夹
# 输出:     CCS_DIR/<会话>/rest<NN>/ 下的预处理结果和 ccs_restprep.log
#           CCS_DIR/rest_list.list
# 数据依赖: ccs_pre_bids2ccs.py；ccs_prep_all_01_anat.sh（结构像：anat<NN>/reg、segment 和 FreeSurfer 夹）
# 代码依赖: 同一个文件夹里的 ccs_01_funcpreproc.sh、ccs_02_funcbbregister_luo.sh、ccs_02_funcregister.sh、
#           ccs_03_funcsegment_luo.sh、ccs_04_funcAROMA.sh、ccs_04_funcnuisance.sh、ccs_05_funcpreproc_cortex_final.sh；
#           FreeSurfer、FSL、AFNI、ICA-AROMA；python3 + nibabel（多 T1 会话核对 anat 配对时用）
# 日志:
#   2026-12-20: 选 FreeSurfer 夹的规则和 ccs_prep_all_03_fs2ciftify.sh 统一成 pick_fs_anat（清单优先，有歧义就报错）；
#               多 T1 会话开跑前加一步 anat 配对的内容核对
# ============================================================

set -euo pipefail

# ====== 1 路径配置 ======
# ccs_01 到 ccs_05 的子脚本和本脚本放在同一个文件夹
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# CCS 软件的文件夹，里面要有 extool/ICA-AROMA；也可以用 --CCS_APP 指定
CCS_APP="${CCS_APP:-}"

# ====== 2 参数设置 ======
# 用 --CCS_DIR、--SUBJECTS_DIR 指定
CCS_DIR=""
SUBJECTS_DIR=""

# rest_list：文件路径；留空 () 则自动找 CCS_DIR 下所有会话的 rest* 夹；或括号数组、空格隔开的字符串。
# 条目写 <会话>（处理它的全部 rest）或 <会话>/rest01
rest_list=()
# fs_anat_dir：清单文件（.list/.txt，每行一个）；或括号数组、空格隔开的字符串；留空表示不给清单。
# 条目是 FreeSurfer 夹名，如 001_01_r02。清单里指明了的会话一律用清单；没指明的会话在 SUBJECTS_DIR 里
# 必须恰好一个候选（同名的夹，或唯一的 <会话>_r<数字> 夹），否则报错。规则见 pick_fs_anat
fs_anat_dir=""

TR=2
slice_order="alt+z"
FWHM=6
rest_name="rest"
num_dropping=5
standard_template="${FSLDIR}/data/standard/MNI152_T1_2mm.nii.gz"
fsaverage="fsaverage5"
anat_reg_refine=false
log_dir=""

reprep=false
gs_removal=true
filter=false
max_parallel=20

# --- 命令行参数 ---
show_help() {
  echo "Usage: $0 --CCS_DIR /path/to/ccs_dir [OPTIONS]"
  echo
  echo "Options:"
  echo "  --CCS_APP CCS_APP_dir"
  echo "  --CCS_DIR CCS_DIR"
  echo "  --SUBJECTS_DIR SUBJECTS_DIR"
  echo "  --rest_list rest_list：清单文件或空格隔开的字符串"
  echo "  --fs_anat_dir fs_anat_dir：清单文件或空格隔开的字符串"
  echo "  --TR TR"
  echo "  --numDropping numDropping, default: 5"
  echo "  --sliceOrder sliceOrder, e.g. alt+z, alt-z, seq+z, seq-z, etc."
  echo "  --FWHM FWHM, should be 1-2 times of the acquisition voxel size"
  echo "  --rest_name rest_name, default: rest"
  echo '  --standard_template standard_template, default: ${FSLDIR}/data/standard/MNI152_T1_2mm.nii.gz'
  echo "  --fsaverage fsaverage, default: fsaverage5"
  echo "  --anat_reg_refine true|false, default: false"
  echo "  --log_dir log_dir, default: CCS_DIR/subject/rest_dir_name/ccs_restprep.log"
  echo "  --max_parallel N, default: 40"
  echo "  --filter true|false, default: false"
  echo "  --gs_removal true|false, default: true"
  echo "  --reprep true|false, default: false"
  echo "  --help"
  exit 0
}

# 默认值可能是数组；给数组变量赋字符串只会替换第 0 个元素、保留其余元素，所以这里整体替换成单元素数组
while [[ $# -gt 0 ]]; do
  case "$1" in
    --CCS_APP) CCS_APP="$2"; shift 2;;
    --CCS_DIR) CCS_DIR="$2"; shift 2;;
    --SUBJECTS_DIR) SUBJECTS_DIR="$2"; shift 2;;
    --rest_list) rest_list=("$2"); shift 2;;
    --fs_anat_dir) fs_anat_dir=("$2"); shift 2;;
    --TR) TR="$2"; shift 2;;
    --numDropping) num_dropping="$2"; shift 2;;
    --sliceOrder) slice_order="$2"; shift 2;;
    --FWHM) FWHM="$2"; shift 2;;
    --rest_name) rest_name="$2"; shift 2;;
    --standard_template) standard_template="$2"; shift 2;;
    --fsaverage) fsaverage="$2"; shift 2;;
    --anat_reg_refine) anat_reg_refine="$2"; shift 2;;
    --log_dir) log_dir="$2"; shift 2;;
    --max_parallel) max_parallel="$2"; shift 2;;
    --filter) filter="$2"; shift 2;;
    --gs_removal) gs_removal="$2"; shift 2;;
    --reprep) reprep="$2"; shift 2;;
    --help) show_help;;
    *) echo "Unknown option: $1"; exit 1;;
  esac
done

# --- 检查路径和子脚本 ---
if [[ ! -d "${CCS_DIR}" || ! -d "${SUBJECTS_DIR}" ]]; then
  echo "ERROR: 请用 --CCS_DIR 和 --SUBJECTS_DIR 指定存在的文件夹" >&2
  exit 1
fi
if [[ ! -d "${CCS_APP}/extool/ICA-AROMA" ]]; then
  echo "ERROR: 找不到 ICA-AROMA：${CCS_APP}/extool/ICA-AROMA；请用 --CCS_APP 指定 CCS 软件的文件夹" >&2
  exit 1
fi
for step in ccs_01_funcpreproc.sh ccs_02_funcbbregister_luo.sh ccs_02_funcregister.sh ccs_03_funcsegment_luo.sh \
  ccs_04_funcAROMA.sh ccs_04_funcnuisance.sh ccs_05_funcpreproc_cortex_final.sh; do
  if [[ ! -f "${script_dir}/${step}" ]]; then
    echo "ERROR: 缺少子脚本：${script_dir}/${step}" >&2
    exit 1
  fi
done

# --- rest 名单 ---
# "${rest_list[*]}" 把数组全部元素拼成一个字符串，这样文件路径、数组、字符串三种写法都能判断和拆分
if [[ -f "${rest_list[*]}" ]]; then
  mapfile -t rest_list < "${rest_list[*]}"
elif [[ ${#rest_list[@]} -eq 0 ]]; then
  all_subjects=()
  mapfile -t subjects_tmpa < <(find "${CCS_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \;)
  for sub in "${subjects_tmpa[@]}"; do
    mapfile -t rest_dirs < <(find "${CCS_DIR}/${sub}" -maxdepth 1 -type d -name 'rest*' -exec basename {} \;)
    for rest_dir in "${rest_dirs[@]}"; do
      rest_base=$(basename "${rest_dir}")
      all_subjects+=("${sub}/${rest_base}")
    done
  done
  mapfile -t rest_list < <(printf "%s\n" "${all_subjects[@]}" | sort -V)
else
  read -ra rest_list <<< "${rest_list[*]}"
fi

printf "%s\n" "${rest_list[@]}" > "${CCS_DIR}/rest_list.list"

# --- FreeSurfer 夹清单 ---
if [[ "${fs_anat_dir[*]}" == *.list || "${fs_anat_dir[*]}" == *.txt ]]; then
  # 给的是清单文件却不存在时直接退出，避免后面把所有多 T1 会话都报成找不到夹
  if [[ ! -f "${fs_anat_dir[*]}" ]]; then
    echo "错误：指定的 fs_anat_dir 文件不存在：${fs_anat_dir[*]}"
    exit 1
  fi
  mapfile -t fs_anat_list < "${fs_anat_dir[*]}"
elif [[ -z "${fs_anat_dir[*]// /}" ]]; then
  fs_anat_list=()
else
  read -ra fs_anat_list <<< "${fs_anat_dir[*]}"
fi

# --- SUBJECTS_DIR 下的夹 ---
# -L 跟随软链接：两次会话的被试，没选中结构像的那个 session 在 SUBJECTS_DIR 里是指向选中 session 的软链接
# 不加 -L 时 find -type d 看不到它，这些 session 会全部报 No subject_dir found
mapfile -t subjects_list < <(find -L "${SUBJECTS_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -V)

if [ "${#rest_list[@]}" -lt "${max_parallel}" ]; then max_parallel=${#rest_list[@]}; fi

# ====== 3 主逻辑 ======
wait_for_jobs() {
  while true; do
    jobs_running=$(jobs -rp | wc -l)
    (( jobs_running < max_parallel )) && break
    sleep 2
  done
}
# 给会话选 FreeSurfer 夹。02、03 各放一份同样的代码，改动时两处一起改。
#   1. fs_anat_dir 清单里指明了这个会话（<会话> 或 <会话>_r<数字>）→ 用清单；列了不止一个或夹不在 SUBJECTS_DIR 里 → 报错
#   2. 否则 SUBJECTS_DIR 里这个会话名下的夹必须恰好一个（同名的夹，或 <会话>_r<数字> 的夹）；一个都没有或有多个 → 报错
# 成功时把夹名写入 subject_dir 并返回 0；失败时打印原因并返回 1，调用方跳过这个会话
pick_fs_anat() {
  local subject="$1" s listed="" n_listed=0 cand=()
  subject_dir=""
  for s in "${fs_anat_list[@]}"; do
    if [[ "${s}" == "${subject}" || "${s}" =~ ^${subject}_r[0-9]+$ ]]; then
      n_listed=$((n_listed + 1)); listed="${s}"
    fi
  done
  if [ "${n_listed}" -gt 1 ]; then
    echo "[ERROR] ${subject}: fs_anat_dir 清单里为它列了不止一个夹，只能留一个" >&2
    return 1
  fi
  if [ "${n_listed}" -eq 1 ]; then
    for s in "${subjects_list[@]}"; do
      if [[ "${s}" == "${listed}" ]]; then subject_dir="${listed}"; return 0; fi
    done
    echo "[ERROR] ${subject}: fs_anat_dir 清单指定的夹 ${listed} 不在 SUBJECTS_DIR 里" >&2
    return 1
  fi
  for s in "${subjects_list[@]}"; do
    if [[ "${s}" == "${subject}" || "${s}" =~ ^${subject}_r[0-9]+$ ]]; then cand+=("${s}"); fi
  done
  if [ "${#cand[@]}" -eq 1 ]; then subject_dir="${cand[0]}"; return 0; fi
  if [ "${#cand[@]}" -eq 0 ]; then
    echo "[ERROR] ${subject}: SUBJECTS_DIR 里没有它的 FreeSurfer 夹（同名的夹或 ${subject}_r<数字>），请在 fs_anat_dir 里指定" >&2
    return 1
  fi
  echo "[ERROR] ${subject}: SUBJECTS_DIR 里有 ${#cand[@]} 个候选（${cand[*]}），请在 fs_anat_dir 里指定一个" >&2
  return 1
}

# 多 T1 会话用：核对 CCS 的 anat<NN> 和选中的 FreeSurfer 夹是否出自同一幅 T1。
# anat<NN>/reg/highres_head.nii.gz 是 ccs_prep_all_01_anat.sh 跑完 recon 后从这个夹的 mri/orig.mgz 导出的，两者应逐体素相同；
# 不同说明 anat 夹被改过名或调过编号。需要带 nibabel 的 python3；缺文件、缺 python 或读不出来时只提示，不拦
check_anat_pairing() {
  local subject="$1" fs_dir="$2" run rc
  run=$(echo "${fs_dir}" | perl -ne 'print "$1\n" if /_r(\d+)/')
  local fs_orig="${SUBJECTS_DIR}/${fs_dir}/mri/orig.mgz"
  local anat_head="${CCS_DIR}/${subject}/anat${run}/reg/highres_head.nii.gz"
  if [ ! -f "${fs_orig}" ] || [ ! -f "${anat_head}" ]; then
    echo "[WARN] ${subject}: 缺 ${fs_orig} 或 ${anat_head}，无法核对 anat 配对" >&2
    return 0
  fi
  if ! python3 -c 'import nibabel' >/dev/null 2>&1; then
    echo "[WARN] ${subject}: python3 里没有 nibabel，跳过 anat 配对的内容核对" >&2
    return 0
  fi
  python3 - "${fs_orig}" "${anat_head}" <<'PYEOF'
import sys
import numpy as np
import nibabel as nib
try:
    a, b = (nib.load(p) for p in sys.argv[1:3])
    same = a.shape[:3] == b.shape[:3] and np.array_equal(np.asanyarray(a.dataobj), np.asanyarray(b.dataobj))
except Exception as e:
    print(f'[WARN] 图像读不出来，无法核对 anat 配对: {e}', file=sys.stderr)
    sys.exit(2)
sys.exit(0 if same else 1)
PYEOF
  rc=$?
  if [ "${rc}" -eq 1 ]; then
    echo "[ERROR] ${subject}: anat${run} 和 FreeSurfer 夹 ${fs_dir} 不是出自同一幅 T1（anat 夹被改名或调过编号？）" >&2
    return 1
  fi
  return 0
}

for tmp_rest in "${rest_list[@]}"; do
  # 条目带 / 的是指定的 rest 夹，否则处理该会话下全部 rest* 夹
  if [[ "${tmp_rest}" == *"/"* ]]; then
    rest_dirs=("${tmp_rest}")
  else
    mapfile -t rest_dirs < <(find "${CCS_DIR}/${tmp_rest}" -maxdepth 1 -type d -name 'rest*' | sed "s#^${CCS_DIR}/##")
  fi

  for rest_dir in "${rest_dirs[@]}"; do
    subject=$(dirname "${rest_dir}")
    rest_dir_name=$(basename "${rest_dir}")

    # 最后一步的输出文件
    if [ "${gs_removal}" = true ]; then
      last_file="${CCS_DIR}/${subject}/${rest_dir_name}/gs-removal/${rest_name}.pp.sm${FWHM}.${fsaverage}.rh.nii.gz"
    else
      last_file="${CCS_DIR}/${subject}/${rest_dir_name}/${rest_name}.pp.sm${FWHM}.${fsaverage}.rh.nii.gz"
    fi

    # 已有最后一步的输出就跳过，reprep=true 才重跑
    if [ -f "${last_file}" ] && [ "${reprep}" = false ]; then
      echo "[INFO] Skipping ${subject}/${rest_dir_name} - output file already exists: ${last_file}"
      continue
    fi

    # 给这个 rest 找配对的 FreeSurfer 夹 subject_dir，规则见 pick_fs_anat
    if ! pick_fs_anat "${subject}"; then
      continue
    fi

    # 多 T1 会话（选中的夹带 _r）：核对 anat 夹和这个夹是否出自同一幅 T1，不是就跳过
    if [[ "${subject_dir}" == *"_r"* ]] && ! check_anat_pairing "${subject}" "${subject_dir}"; then
      continue
    fi
    echo "[CCS - INFO] Processing: ${subject} / ${rest_dir_name}"

    (
      # subject_dir 带 _r 时，anat 夹的数字跟着 _r 走
      if [[ "${subject_dir}" == *"_r"* ]]; then
        run=$(echo "${subject_dir}" | perl -ne 'print "$1\n" if /_r(\d+)/')
        anat_dir_name="anat${run}"
      else
        # -L 同上：没选中结构像的 session 下，anat<NN> 是指向选中 session 的 anat 夹的软链接
        mapfile -t anat_dirs_here < <(find -L "${CCS_DIR}/${subject}" -maxdepth 1 -type d -name 'anat*' | sort -V)
        # 不带 _r 的 FreeSurfer 夹只在会话只有一个 anat 夹时才会由结构像脚本生成；这里却有多个 anat 夹，
        # 说明夹被手工改过名，无法判断它对应哪个 T1，取排最后的那个可能配错
        if [ "${#anat_dirs_here[@]}" -gt 1 ]; then
          echo "[ERROR] ${subject}: FreeSurfer 夹 ${subject_dir} 不带 _r，但会话有 ${#anat_dirs_here[@]} 个 anat 夹，无法确定对应哪个 T1；请把 fs_anat_dir 写成 <会话>_r<数字>"
          exit 1
        fi
        if [ "${#anat_dirs_here[@]}" -eq 0 ]; then
          echo "[ERROR] ${subject}: CCS 会话夹下没有 anat* 夹"
          exit 1
        fi
        anat_dir_name=$(basename "${anat_dirs_here[-1]}")
      fi

      if [[ -n "${log_dir}" ]]; then
        log_file="${log_dir}/${subject}_${rest_dir_name}.log"
      else
        log_file="${CCS_DIR}/${subject}/${rest_dir_name}/ccs_restprep.log"
      fi

      # 子脚本的退出状态没有逐一核实，正常情况下也可能返回非零；
      # 这里关掉 -e，保持原来"一步失败仍继续下一步"的行为，是否成功看日志末尾的 Finished 行
      set +e
      {
        echo "[INFO] Freesurfer version: $(recon-all -version | head -n 1)"
        echo "[INFO] FREESURFER_HOME: ${FREESURFER_HOME}"
        echo "[INFO] FSL version: $(cat "${FSLDIR}/etc/fslversion")"
        echo "[INFO] FSLDIR: ${FSLDIR}"
        echo "[INFO] AFNI version: $(afni -ver 2>/dev/null)"
        echo "-*-*-*-*-*-*-*-**-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*-*"
        echo "                              "
        echo "[INFO] Starting processing: ${subject} / ${rest_dir_name}"
        echo "[INFO] anat_dir_name: ${anat_dir_name}; anat image in SUBJECTS_DIR: ${SUBJECTS_DIR}/${subject_dir}"
        echo "[INFO] Params: TR=${TR}, FWHM=${FWHM}, sliceOrder=${slice_order}, numDropping=${num_dropping}"

        # PREPROCESSING
        "${script_dir}/ccs_01_funcpreproc.sh" "${subject}" "${CCS_DIR}" "${rest_name}" "${num_dropping}" "${TR}" "${anat_dir_name}" "${rest_dir_name}" "${slice_order}"

        # PreBBR
        # fslroi ${CCS_DIR}/${subject}/${rest_dir_name}/${rest_name}_gms.nii.gz ${CCS_DIR}/${subject}/${rest_dir_name}/${rest_name}_fsimage.nii.gz 0 1
        # first_image=${CCS_DIR}/${subject}/${rest_dir_name}/${rest_name}_fsimage.nii.gz

        # BBR：末尾的 first_image 参数已注释掉，子脚本内部用 example_func_brain.nii.gz
        "${script_dir}/ccs_02_funcbbregister_luo.sh" "${subject}" "${CCS_DIR}" "${rest_dir_name}" "${rest_name}" "${fsaverage}" "${SUBJECTS_DIR}" "${subject_dir}"
        "${script_dir}/ccs_02_funcregister.sh" "${subject}" "${CCS_DIR}" "${anat_dir_name}" "${rest_dir_name}" "${standard_template}" "${anat_reg_refine}" "reg"

        # SEGMENTATION
        "${script_dir}/ccs_03_funcsegment_luo.sh" "${subject}" "${CCS_DIR}" "${rest_name}" "${anat_dir_name}" "${rest_dir_name}" "${SUBJECTS_DIR}" "${subject_dir}"

        # AROMA
        "${script_dir}/ccs_04_funcAROMA.sh" "${subject}" "${CCS_DIR}" "${anat_dir_name}" "${rest_dir_name}" "${rest_name}" "${CCS_APP}/extool/ICA-AROMA" 6 0

        # NUISANCE
        "${script_dir}/ccs_04_funcnuisance.sh" "${subject}" "${CCS_DIR}" "${rest_name}" "${rest_dir_name}" false

        # FINAL: detrend, smooth, and transform to fsaverage
        "${script_dir}/ccs_05_funcpreproc_cortex_final.sh" "${subject}" "${CCS_DIR}" "${rest_name}" "${anat_dir_name}" "${rest_dir_name}" "${fsaverage}" "${SUBJECTS_DIR}" "reg" "${FWHM}" false "${filter}"
        if [[ "${gs_removal}" == "true" ]]; then
          "${script_dir}/ccs_05_funcpreproc_cortex_final.sh" "${subject}" "${CCS_DIR}" "${rest_name}" "${anat_dir_name}" "${rest_dir_name}" "${fsaverage}" "${SUBJECTS_DIR}" "reg" "${FWHM}" true "${filter}"
        fi

        echo "[INFO] Finished ${subject} / ${rest_dir_name} at $(date)"
      } >> "${log_file}" 2>&1
    ) &
    wait_for_jobs
  done
done
wait

# ====== 附：结构像与功能像的配对规则 ======
# 【结构像这一侧】ccs_prep_all_01_anat.sh：CCS 里每个 anat* 夹各做一次 recon-all。
#   会话夹下 anat* 夹只有 1 个 → FreeSurfer 夹名 = <会话>              例：002_01
#   会话夹下 anat* 夹多于 1 个 → FreeSurfer 夹名 = <会话>_r<anat 后的数字>  例：anat01 → 001_01_r01，anat02 → 001_01_r02
#   配准到 MNI 的矩阵/形变场和分割掩膜写回各自的 anat<NN>/reg、anat<NN>/segment。
#
# 【本脚本的三个输入】
#   rest_list    ：文件路径（按行读）；留空（自动找 CCS_DIR 下所有会话的 rest* 夹）；或空格隔开的字符串、括号数组。
#                  条目写 <会话>（处理它的全部 rest）或 <会话>/rest01。
#   fs_anat_dir  ：清单文件（.list/.txt，按行读）；或空格隔开的字符串、括号数组（多项时每个会话各写一项）；留空表示不给清单。
#                  命令行 --rest_list、--fs_anat_dir 会整体替换默认值。
#                  条目是 FreeSurfer 夹名，如 001_01_r02；同一个会话在清单里只能有一项。
#
# 【给会话选 FreeSurfer 夹 subject_dir 的规则】见 pick_fs_anat；ccs_prep_all_03_fs2ciftify.sh 里是同一段代码，改动时两处一起改
#   1. fs_anat_dir 清单里指明了这个会话（<会话> 或 <会话>_r<数字>）→ 用清单
#      清单里为它列了不止一个，或指定的夹不在 SUBJECTS_DIR 里 → "[ERROR] ..."，跳过这个 rest
#   2. 清单没提这个会话 → SUBJECTS_DIR 里这个会话名下的夹必须恰好一个（同名的夹，或 <会话>_r<数字> 的夹）
#      一个都没有，或有多个 → "[ERROR] ..."，跳过这个 rest；有多个时在清单里指定一个
#
# 【再定 anat_dir_name（CCS 里对应的 anat 夹）】
#   subject_dir 带 _r<数字> → anat<数字>（_r02 → anat02）
#   subject_dir 不带 _r     → 会话夹下 anat* 里 sort -V 排最后的那个（单 T1 → anat01）
#   不带 _r 的夹只应在会话仅有一个 anat 夹时存在；若此时会话有多个 anat 夹（夹被手工改过名），
#   无法判断它对应哪个 T1，脚本报 "[ERROR] ... 不带 _r，但会话有 N 个 anat 夹" 并退出该任务，而不是取排最后的那个。
#   手工改名过的会话，要把 fs_anat_dir 写成真正的 <会话>_r<数字> 夹名。
#   多 T1 会话（选中的夹带 _r<数字>）开跑之前核对一次：anat<NN>/reg/highres_head.nii.gz 要和这个夹的 mri/orig.mgz 逐体素相同，
#   不同就报 "[ERROR] ... 不是出自同一幅 T1" 并跳过这个 rest（见 check_anat_pairing）。
#
# 【两者在下游的分工】必须指向同一个 T1，否则功能→结构用一个 T1 的表面、结构→MNI 用另一个 T1 的形变场：
#   subject_dir   → ccs_02_funcbbregister_luo.sh（bbregister --s，要求 scripts/recon-all.done）、ccs_03_funcsegment_luo.sh
#   anat_dir_name → ccs_01_funcpreproc.sh、ccs_02_funcregister.sh（用 anat<NN>/reg 把功能像送到 MNI）、
#                   ccs_04_funcAROMA.sh、ccs_05_funcpreproc_cortex_final.sh
#   实际用了哪个夹记在 rest0N/ccs_restprep.log（anat image in SUBJECTS_DIR 那一行）和 reg/bbregister.dof6.dat 的首行。
#   本脚本只选用，不删除、不改名 SUBJECTS_DIR 里的任何夹。
#
# 【跳过】最后一个输出文件已存在就跳过（gs_removal=true 时是 rest0N/gs-removal/rest.pp.sm<FWHM>.<fsaverage>.rh.nii.gz），
#   reprep=true 才重跑。
#
# 【和 HCP 那一步的关系】ccs_prep_all_03_fs2ciftify.sh 用的是同一条选夹规则（pick_fs_anat，两处代码相同），
#   两步传同样的 SUBJECTS_DIR 和 fs_anat_dir，就会选到同一个 T1。
#   HCP 那一步会临时建链接 SUBJECTS_DIR/<会话> → <会话>_r0N，跑完删掉链接（夹本身保留），
#   并在 HCP 输出夹的 anatfile.txt 里记下用的是哪个 _r 夹。

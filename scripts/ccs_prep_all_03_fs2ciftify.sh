#!/usr/bin/env bash
set -euo pipefail

# ====== 1 路径配置 ======
# 运行前用环境变量给出这三个文件夹
hcp_mesh="${HCP_MESH:-}"          # HCP S1200 网格（10k、32k）所在的文件夹
msm_hocr="${MSM_HOCR:-}"          # MSM_HOCR 程序所在的文件夹
venv_ciftify="${CIFTIFY_VENV:-}"  # 装了 ciftify 的 Python 虚拟环境

# ====== 2 参数设置 ======
# 用同名的命令行选项指定
CIFTIFY_WORKDIR=""
SUBJECTS_DIR=""
CCS_DIR=""

# fs_anat_dir：FreeSurfer 夹清单文件（.list/.txt，每行一个）；或空格隔开的字符串；留空表示不给清单。
# 条目如 001_01_r02。清单里指明了的会话一律用清单；没指明的会话在 SUBJECTS_DIR 里必须恰好一个候选
# （同名的夹，或唯一的 <会话>_r<数字> 夹），否则报错。规则和功能像那一步相同，见 pick_fs_anat
fs_anat_dir=""

# rest_list：留空则处理 CCS_DIR 下全部 rest* 夹；或清单文件（.list/.txt）；或空格隔开的字符串，如 '001_01/rest01 001_01/rest02'
rest_list=""
# 只处理以这个前缀开头的 rest；留空不过滤
prefix=""
# CCS 里 rest 文件的名字
rest_file_name="rest_pp_sm0.nii.gz"
# anat / rest / gsremove / rest+gsremove / delete_unfinish
action="rest+gsremove"
max_jobs=30

# --- 命令行参数 ---
show_help() {
  echo "Usage: $0 --CIFTIFY_WORKDIR CIFTIFY_WORKDIR --SUBJECTS_DIR SUBJECTS_DIR --CCS_DIR CCS_DIR --rest_list rest_list --prefix prefix --fs_anat_list fs_anat_list --max_jobs max_jobs --action action"
  echo
  echo "Options:"
  echo "  --CIFTIFY_WORKDIR    present-value: $CIFTIFY_WORKDIR"
  echo "  --SUBJECTS_DIR       present-value: $SUBJECTS_DIR"
  echo "  --CCS_DIR            present-value: $CCS_DIR"
  echo "  --rest_list          present-value: ${rest_list[*]}, which is a list like '001_01/rest01 001_01/rest02'; if rest_list is empty, all rest in CCS_DIR will be processed"
  echo "  --prefix             present-value: ${prefix}, if prefix is not empty, only rest with prefix will be processed"
  echo "  --fs_anat_dir        present-value: ${fs_anat_dir[*]}, if a rest have multiple anat to pair, you can use this option to specify the anat list"
  echo "  --rest_file_name     present-value: ${rest_file_name}, the name of the rest file in CCS_DIR"
  echo "  --max_jobs           present-value: ${max_jobs}, how many jobs to run in parallel"
  echo "  --action             present-value: ${action}, should be one of following: anat, rest, gsremove, rest+gsremove, delete_unfinish"
  echo "  --help"
  exit 0
}

# 默认值可能是数组；给数组变量赋字符串只会替换第 0 个元素、保留其余元素，所以这里整体替换成单元素数组
# 选项后面缺少值时 shift 2 失败而参数不动，会在这里死循环；--help 不带值
while [[ $# -gt 0 ]]; do
  if [ $# -lt 2 ] && [ "$1" != "--help" ]; then
    echo "ERROR: Missing value for option: $1"
    exit 1
  fi
  case "$1" in
    --CIFTIFY_WORKDIR) CIFTIFY_WORKDIR="$2"; shift 2;;
    --SUBJECTS_DIR) SUBJECTS_DIR="$2"; shift 2;;
    --CCS_DIR) CCS_DIR="$2"; shift 2;;
    --rest_list) rest_list=("$2"); shift 2;;
    --prefix) prefix="$2"; shift 2;;
    --fs_anat_dir) fs_anat_dir=("$2"); shift 2;;
    --max_jobs) max_jobs="$2"; shift 2;;
    --action) action="$2"; shift 2;;
    --rest_file_name) rest_file_name="$2"; shift 2;;
    --help) show_help;;
    *) echo "Unknown option: $1"; exit 1;;
  esac
done

if [[ -z "${CIFTIFY_WORKDIR}" || ! -d "${SUBJECTS_DIR}" || ! -d "${CCS_DIR}" ]]; then
  echo "ERROR: 请用 --CIFTIFY_WORKDIR、--SUBJECTS_DIR、--CCS_DIR 指定文件夹（后两个要已经存在）" >&2
  exit 1
fi
if [[ ! -d "${hcp_mesh}" || ! -d "${msm_hocr}" || ! -d "${venv_ciftify}" ]]; then
  echo "ERROR: 请先设置环境变量 HCP_MESH、MSM_HOCR、CIFTIFY_VENV，指向存在的文件夹" >&2
  exit 1
fi

# ====== 3 依赖加载 ======
# ciftify 和 MSM 在各自的虚拟环境/目录里；ciftify 按 CIFTIFY_WORKDIR 和 SUBJECTS_DIR 两个环境变量找输入输出
# shellcheck disable=SC1091
source "${venv_ciftify}/bin/activate"
export PATH="${msm_hocr}:${PATH}"
export CIFTIFY_WORKDIR="${CIFTIFY_WORKDIR}"
export SUBJECTS_DIR="${SUBJECTS_DIR}"
export OMP_NUM_THREADS=2

# ====== 4 主逻辑 ======
# --- rest 名单 ---
# 留空：找 CCS_DIR 下每个会话的全部 rest* 夹；.list/.txt 文件：按行读；其他：按空白拆分
if [[ -z "${rest_list[*]// /}" ]]; then
  rest_list=()
  mapfile -t subses_list < <(find "${CCS_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -V)
  for subses in "${subses_list[@]}"; do
    mapfile -t rest_dirs < <(find "${CCS_DIR}/${subses}" -maxdepth 1 -type d -name 'rest*')
    for rest_dir in "${rest_dirs[@]}"; do
      rest_list+=("${subses}/$(basename "${rest_dir}")")
    done
  done
elif [[ "${rest_list[*]}" == *.list || "${rest_list[*]}" == *.txt ]]; then
  if [[ ! -f "${rest_list[*]}" ]]; then
    echo "错误：指定的 rest_list 文件不存在：${rest_list[*]}"
    exit 1
  fi
  mapfile -t rest_list < "${rest_list[*]}"
else
  read -ra rest_list <<< "${rest_list[*]}"
fi

# 只保留以前缀开头的
if [ -n "${prefix}" ]; then
  mapfile -t rest_list < <(printf "%s\n" "${rest_list[@]}" | grep "^${prefix}")
fi

# 数组为空时 printf 仍会输出一个空行，mapfile 会读成一个空字符串元素；只有非空才排序
if [ "${#rest_list[@]}" -gt 0 ]; then
  mapfile -t rest_list < <(printf "%s\n" "${rest_list[@]}" | sort -V)
fi

# 一个 rest 都没有时直接退出：继续跑的话 rest_list 里会是一个空字符串，后面拿着它去匹配、去跑 wb_command，
# max_jobs 也会变成 0
if [ "${#rest_list[@]}" -eq 0 ]; then
  echo "ERROR: rest_list is empty (no rest* folder under CCS_DIR, or prefix matched nothing)."
  exit 1
fi

mkdir -p "${CIFTIFY_WORKDIR}"
printf "%s\n" "${rest_list[@]}" > "${CIFTIFY_WORKDIR}/rest_list2ciftify.list"

# rest 条目里 / 前面的部分是会话；没有 / 的条目本身就是会话
subses_list=()
for rest in "${rest_list[@]}"; do
  if [[ "${rest}" == *"/"* ]]; then
    subses_list+=("$(dirname "${rest}")")
  else
    subses_list+=("${rest}")
  fi
done
mapfile -t subses_list < <(printf "%s\n" "${subses_list[@]}" | sort -V | uniq)

# --- FreeSurfer 夹清单 ---
if [[ "${fs_anat_dir[*]}" == *.list || "${fs_anat_dir[*]}" == *.txt ]]; then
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
echo "fs_anat_list: ${fs_anat_list[*]}"

# -L 跟随软链接：两次会话的被试，没选中结构像的那个 session 在 SUBJECTS_DIR 里是指向选中 session 的软链接
# 不加 -L 时这些 session 不在清单里：结构像阶段不给它建 HCP 夹，rest 阶段报
# No valid subject found；它名下的 _r 夹还会被当成该会话唯一的夹而临时链接过去，跑完把这条软链接删掉
mapfile -t subjects_list < <(find -L "${SUBJECTS_DIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -V)

if [ "${#rest_list[@]}" -lt "${max_jobs}" ]; then max_jobs=${#rest_list[@]}; fi

# 下面是真正跑处理的部分。各步失败不拦截：原来就是"一步失败继续下一步"，跑不完的视作失败、删了重跑；
# 工具的退出状态不逐一核实，不让 -e 把整批停掉。这里关掉 -e，保留 -u 和 pipefail
set +e

wait_for_jobs() {
  while true; do
    jobs_running=$(jobs -rp | wc -l)
    (( jobs_running < max_jobs )) && break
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

# --- 阶段 1：结构像（ciftify_recon_all） ---
# 每个会话用哪个 FreeSurfer 夹由 pick_fs_anat 决定，和功能像那一步（ccs_prep_all_02_func.sh）是同一条规则。
# 夹名带 _r 时临时链接成会话名来跑，HCP 夹按会话名存放，并把用的是哪个夹记进 anatfile.txt。
# HCP 夹已存在就跳过；它的 anatfile.txt 和现在选中的夹不一致时只提示，不自动重建
if [ "${action}" = "anat" ] || [ "${action}" = "rest+gsremove" ] || [ "${action}" = "gsremove" ] || [ "${action}" = "rest" ]; then
  for subject in "${subses_list[@]}"; do
    if ! pick_fs_anat "${subject}"; then
      continue
    fi

    if [ -d "${CIFTIFY_WORKDIR}/${subject}" ]; then
      anat_file="${CIFTIFY_WORKDIR}/${subject}/anatfile.txt"
      if [ -s "${anat_file}" ] && [ "$(cat "${anat_file}")" != "${subject_dir}" ]; then
        echo "[WARN] ${subject}: HCP 夹是用 $(cat "${anat_file}") 建的，现在选中的是 ${subject_dir}；要换成现在选中的，请先删掉 ${CIFTIFY_WORKDIR}/${subject}"
      fi
      continue
    fi

    (
      echo "Processing ${subject}: ${subject_dir}"
      if [[ "${subject_dir}" == *"_r"* ]]; then
        # -sfn：上次中断留下的旧链接会被替换成指向这次的夹；名字被真实目录占用时仍然报错
        ln -sfn "${SUBJECTS_DIR}/${subject_dir}" "${SUBJECTS_DIR}/${subject}"
        ciftify_recon_all --fs-subjects-dir "${SUBJECTS_DIR}" --ciftify-work-dir "${CIFTIFY_WORKDIR}" --no-symlinks "${subject}"
        printf "%s\n" "${subject_dir}" > "${CIFTIFY_WORKDIR}/${subject}/anatfile.txt"
        # 删掉的是刚建的临时链接，不是夹
        rm -f "${SUBJECTS_DIR}/${subject}"
      else
        ciftify_recon_all --fs-subjects-dir "${SUBJECTS_DIR}" --ciftify-work-dir "${CIFTIFY_WORKDIR}" --no-symlinks "${subject_dir}"
        printf "%s\n" "${subject_dir}" > "${CIFTIFY_WORKDIR}/${subject_dir}/anatfile.txt"
      fi
    ) &
    wait_for_jobs
  done
  wait
fi

# --- 阶段 2：rest（ciftify_subject_fmri） ---
rest_list2ciftify=()

if [ "${action}" = "rest" ] || [ "${action}" = "rest+gsremove" ] || [ "${action}" = "gsremove" ]; then
  # CIFTIFY_WORKDIR 下已有的 HCP 夹，倒序：前缀匹配时优先取带 _r 的
  mapfile -t hcp_subjects_desc < <(find "${CIFTIFY_WORKDIR}" -mindepth 1 -maxdepth 1 -type d | sed "s#^${CIFTIFY_WORKDIR}/##" | sort -r)

  tmp_file=$(mktemp)

  for tmp_rest in "${rest_list[@]}"; do
    # 条目带 / 的是指定的 rest 夹，否则处理该会话下全部 rest* 夹
    if [[ "${tmp_rest}" == *"/"* ]]; then
      rest_dirs=("${tmp_rest}")
    else
      mapfile -t rest_dirs < <(find "${CCS_DIR}/${tmp_rest}" -maxdepth 1 -type d -name 'rest*' | sed "s#^${CCS_DIR}/##" | sort -V)
    fi

    for rest_dir in "${rest_dirs[@]}"; do
      tmp_subject=$(dirname "${rest_dir}")
      rest_dir_name=$(basename "${rest_dir}")

      # 给这个会话找 HCP 夹：优先完全同名，否则取第一个前缀匹配的
      subject=""
      if printf '%s\n' "${hcp_subjects_desc[@]}" | grep -Fxq "${tmp_subject}"; then
        subject="${tmp_subject}"
      else
        for hcp_subject in "${hcp_subjects_desc[@]}"; do
          if [[ "${hcp_subject}" == "${tmp_subject}"* ]]; then
            subject="${hcp_subject}"
            break
          fi
        done
      fi

      # 找不到对应的 HCP 夹就跳过
      if [ -z "${subject}" ]; then
        echo "Warning: No valid subject found for ${tmp_subject}" >&2
        continue
      fi

      (
        # 普通的 rest
        if [ "${action}" = "rest" ] || [ "${action}" = "rest+gsremove" ]; then
          output_dir="${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/Results/${rest_dir_name}"
          record=true
          if [ ! -d "${output_dir}" ]; then
            rest_input=$(find "${CCS_DIR}/${rest_dir}" -maxdepth 1 -mindepth 1 -name "${rest_file_name}" | head -n 1)
            # 输入文件不存在时原来不提示，还把它记进已处理名单
            if [ -z "${rest_input}" ]; then
              echo "Warning: input file not found: ${CCS_DIR}/${rest_dir}/${rest_file_name}" >&2
              record=false
            else
              ciftify_subject_fmri --FLIRT-to-T1w "${rest_input}" "${subject}" "${rest_dir_name}"
            fi
          fi
          if [ "${record}" = true ]; then echo "${subject}/${rest_dir_name}" >> "${tmp_file}"; fi
        fi

        # 去全局信号的 rest
        if [ "${action}" = "rest+gsremove" ] || [ "${action}" = "gsremove" ]; then
          rest_dir_name_gs="${rest_dir_name}_gs-removal"
          output_dir="${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/Results/${rest_dir_name_gs}"
          record_gs=true
          if [ ! -d "${output_dir}" ]; then
            rest_input=$(find "${CCS_DIR}/${rest_dir}/gs-removal" -name "${rest_file_name}" | head -n 1)
            if [ -z "${rest_input}" ]; then
              echo "Warning: input file not found: ${CCS_DIR}/${rest_dir}/gs-removal/${rest_file_name}" >&2
              record_gs=false
            else
              ciftify_subject_fmri --FLIRT-to-T1w "${rest_input}" "${subject}" "${rest_dir_name_gs}"
            fi
          fi
          if [ "${record_gs}" = true ]; then echo "${subject}/${rest_dir_name_gs}" >> "${tmp_file}"; fi
        fi
      ) &
      wait_for_jobs
    done
  done
  wait

  mapfile -t rest_list2ciftify < "${tmp_file}"
  printf "%s\n" "${rest_list2ciftify[@]}" > "${CIFTIFY_WORKDIR}/rest_list2ciftify_precessed.list"
  rm -f "${tmp_file}"
fi

# --- 阶段 3：降采样到 10k 并平滑（wb_command） ---
if [ "${action}" = "rest" ] || [ "${action}" = "rest+gsremove" ] || [ "${action}" = "gsremove" ]; then
  for tmp_rest in "${rest_list2ciftify[@]}"; do
    subject=$(dirname "${tmp_rest}")
    rest_dir_name=$(basename "${tmp_rest}")
    hcp_rest_dir="${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/Results/${rest_dir_name}"

    input_file=$(find "${hcp_rest_dir}" -name "rest*_Atlas_s0.dtseries.nii" | head -n 1)
    # prefix 是命令行筛选前缀的变量名，这里另起一个，不覆盖它
    rest_prefix="${rest_dir_name}"
    smoothed_file="${hcp_rest_dir}/${rest_prefix}_Atlas_s4.dtseries.nii"
    resampled_file="${hcp_rest_dir}/${rest_prefix}_Atlas_s4_10k.dtseries.nii"
    resampled_file_unsmoothed="${hcp_rest_dir}/${rest_prefix}_Atlas_s0_10k.dtseries.nii"

    # 找不到 ciftify 的输出时提示并跳过，不再拿着空文件名去跑 wb_command
    if [ -z "${input_file}" ]; then
      echo "Warning: no rest*_Atlas_s0.dtseries.nii in ${hcp_rest_dir}" >&2
      continue
    fi

    # 重采样结果已存在就跳过
    if [[ -f "${resampled_file}" ]]; then
      echo "重采样文件已存在：${resampled_file}"
      continue
    fi

    (
      echo "Processing ${tmp_rest}"

      # 不平滑，只降采样到 10k
      wb_command -cifti-resample \
        "${input_file}" COLUMN "${hcp_mesh}/10k_Greyordinates.dtseries.nii" COLUMN ADAP_BARY_AREA CUBIC \
        "${resampled_file_unsmoothed}" \
        -surface-largest \
        -left-spheres "${hcp_mesh}/32k_fs_LR/S1200.L.sphere.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.L.sphere.10k_fs_LR.surf.gii" \
        -left-area-surfs "${hcp_mesh}/32k_fs_LR/S1200.L.midthickness_MSMAll.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.L.midthickness_MSMAll.10k_fs_LR.surf.gii" \
        -right-spheres "${hcp_mesh}/32k_fs_LR/S1200.R.sphere.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.R.sphere.10k_fs_LR.surf.gii" \
        -right-area-surfs "${hcp_mesh}/32k_fs_LR/S1200.R.midthickness_MSMAll.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.R.midthickness_MSMAll.10k_fs_LR.surf.gii"

      # 在 32k 上平滑
      wb_command -cifti-smoothing \
        "${input_file}" 1.6986436005760381 1.6986436005760381 COLUMN \
        "${smoothed_file}" \
        -left-surface "${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/fsaverage_LR32k/${subject}.L.midthickness.32k_fs_LR.surf.gii" \
        -right-surface "${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/fsaverage_LR32k/${subject}.R.midthickness.32k_fs_LR.surf.gii"

      # 平滑后的再降采样到 10k
      wb_command -cifti-resample \
        "${smoothed_file}" COLUMN "${hcp_mesh}/10k_Greyordinates.dtseries.nii" COLUMN ADAP_BARY_AREA CUBIC \
        "${resampled_file}" \
        -surface-largest \
        -left-spheres "${hcp_mesh}/32k_fs_LR/S1200.L.sphere.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.L.sphere.10k_fs_LR.surf.gii" \
        -left-area-surfs "${hcp_mesh}/32k_fs_LR/S1200.L.midthickness_MSMAll.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.L.midthickness_MSMAll.10k_fs_LR.surf.gii" \
        -right-spheres "${hcp_mesh}/32k_fs_LR/S1200.R.sphere.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.R.sphere.10k_fs_LR.surf.gii" \
        -right-area-surfs "${hcp_mesh}/32k_fs_LR/S1200.R.midthickness_MSMAll.32k_fs_LR.surf.gii" "${hcp_mesh}/10k_fs_LR/S1200.R.midthickness_MSMAll.10k_fs_LR.surf.gii"
    ) &
    wait_for_jobs
  done
  wait
fi

# --- 清理未完成的任务（delete_unfinish） ---
# 日志最后 4 行没有 Done 的视作没跑完：整个夹没跑完就删夹，某个 rest 没跑完就删那个 rest 夹
if [ "${action}" = "delete_unfinish" ]; then
  mapfile -t subjects_list < <(find "${CIFTIFY_WORKDIR}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -V)
  for subject in "${subjects_list[@]}"; do
    log_anat="${CIFTIFY_WORKDIR}/${subject}/cifti_recon_all.log"
    if [ ! -f "${log_anat}" ] || ! tail -n 4 "${log_anat}" | grep -q "Done"; then
      # :? —— 变量为空时拒绝执行，不让 rm -rf 作用到根目录
      rm -rf "${CIFTIFY_WORKDIR:?}/${subject}"
      echo "Deleted: ${subject}"
      continue
    fi

    result_dir="${CIFTIFY_WORKDIR}/${subject}/MNINonLinear/Results"
    mapfile -t tmp_rest_list < <(find "${result_dir}" -maxdepth 1 -type d -name 'rest*' | sed "s#^${result_dir}/##")
    for rest_dir in "${tmp_rest_list[@]}"; do
      log_rest="${result_dir}/${rest_dir}/ciftify_subject_fmri.log"
      if [ ! -f "${log_rest}" ] || ! tail -n 4 "${log_rest}" | grep -q "Done"; then
        rm -rf "${result_dir:?}/${rest_dir}"
        echo "Deleted: ${subject}/${rest_dir}"
      fi
    done
  done
fi

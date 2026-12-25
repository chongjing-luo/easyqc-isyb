function [resultTable, meantsTable, mapData, mapNames] = calc_sfc(ciftiFile, motionFile, outputDir, regionInfo)
%CALC_SFC 从 91k HCP 空间 dtseries 和头动文件计算单个会话的 SFC 并落盘
%   ciftiFile    HCP 91282 行灰质坐标 dtseries（*_Atlas_s4.dtseries.nii）
%   motionFile   头动参数文件（6 列空白文本或 fmriprep *.tsv，由 calc_fd 自动识别）
%   outputDir    输出目录：写出 fd.txt、meants.csv、wholemaps.dscalar.nii、sfc.csv
%   regionInfo   可选，预先 load 的 region_info-new.mat 结构体，批量调用可避免重复读盘
%   依赖同目录 calc_fd、calc_sfc_core、calc_sfc_seed_metrics、scrub_by_interp、
%   region_info-new.mat、第三方 ccs_core_fast4corr 及 cifti-matlab

    arguments
        ciftiFile (1,1) string {mustBeFile}
        motionFile (1,1) string {mustBeFile}
        outputDir (1,1) string {mustBeNonzeroLengthText}
        regionInfo (1,1) struct = struct()
    end

    roiNames = {'lhAMN', 'rhAMN', 'lhDMN', 'rhDMN'};
    if isempty(fieldnames(regionInfo))
        regionInfoFile = fullfile(fileparts(mfilename('fullpath')), 'region_info-new.mat');
        mustBeFile(regionInfoFile);
        regionInfo = load(regionInfoFile, roiNames{:});
    end

    % --- 读取 CIfTI，仅保留双侧皮层顶点（无皮层下）---
    denseTS = cifti_read(char(ciftiFile));
    modelLh = denseTS.diminfo{1}.models{1};
    modelRh = denseTS.diminfo{1}.models{2};
    idxLh = modelLh.start:(modelLh.start + modelLh.count - 1);
    idxRh = modelRh.start:(modelRh.start + modelRh.count - 1);
    cdata = denseTS.cdata([idxLh, idxRh], :);

    % --- 计算 FD（落盘 fd.txt）并运行 SFC 核心 ---
    fd = calc_fd(motionFile, outputDir);
    [resultTable, meantsTable, mapData, mapNames] = calc_sfc_core( ...
        cdata, fd, outputDir, denseTS, idxLh, idxRh, regionInfo);
end

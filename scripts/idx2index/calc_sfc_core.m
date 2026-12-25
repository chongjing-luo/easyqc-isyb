function [resultTable, meantsTable, mapData, mapNames] = calc_sfc_core( ...
    cdata, fd, outputDir, templateCifti, idxLh, idxRh, regionInfo)
%CALC_SFC_CORE 从已切好的双侧皮层时间序列与 FD 计算并写出 SFC 产物
%   cdata          双侧皮层顶点时间序列（59412 x 时间），前左后右，与 regionInfo.idx59k 一致
%   fd             逐时间点帧间位移（时间 x 1，首帧为 0）
%   outputDir      输出目录：写出 meants.csv、wholemaps.dscalar.nii、sfc.csv（fd.txt 由 calc_fd 写出）
%   templateCifti  含 diminfo{1} 的 CIFTI 模板结构体，用于写出 91282 行 wholemaps.dscalar.nii
%   idxLh, idxRh   左/右皮层灰质行在 templateCifti 中的 1 起行索引向量
%   regionInfo     含 lhAMN、rhAMN、lhDMN、rhDMN 字段的种子结构体
%   resultTable    1 x 15 表格：raw/scrubbed 的 SFC 上三角及 percentpassfs、numpassfd、fd_mean
%   meantsTable    时间 x 6 表格：四种子均值、globalSignal、fd
%   mapData        91282 x 4 single 全脑连接图（非皮层行 NaN）
%   mapNames       1 x 4 图名元胞数组（SFC_*）
%   依赖 calc_sfc_seed_metrics、scrub_by_interp、第三方 ccs_core_fast4corr 及 cifti-matlab

    arguments
        cdata {mustBeNumeric}
        fd (:,1) double
        outputDir (1,1) string {mustBeNonzeroLengthText}
        templateCifti (1,1) struct
        idxLh (1,:) double
        idxRh (1,:) double
        regionInfo (1,1) struct
    end

    fdThreshold = 0.5;   % FD 阈值（mm），Power 标准
    roiNames = {'lhAMN', 'rhAMN', 'lhDMN', 'rhDMN'};

    nTime = size(cdata, 2);
    assert(numel(fd) == nTime, 'fd 长度(%d)与 CIfTI 时间点数(%d)不一致', numel(fd), nTime);
    if ~isfolder(outputDir), mkdir(outputDir); end

    %% --- scrub 掩码与插值 ---
    % fd(1)=0 为无前帧的伪值，恒通过掩码；沿用既有口径，未排除首帧
    mask = fd <= fdThreshold;
    numPassFd = sum(mask);
    percentPassFs = numPassFd / numel(mask);

    cdataScrub = scrub_by_interp(cdata, fd, fdThreshold, 1, 1); % 1 TR * 2S

    %% --- 计算 raw 与 scrubbed 的 SFC ---
    [sfcRaw, meantsRaw, sfcWhole] = calc_sfc_seed_metrics( ...
        cdata, regionInfo.lhAMN, regionInfo.rhAMN, regionInfo.lhDMN, regionInfo.rhDMN);
    sfcScrubbed = calc_sfc_seed_metrics( ...
        cdataScrub, regionInfo.lhAMN, regionInfo.rhAMN, regionInfo.lhDMN, regionInfo.rhDMN);

    %% --- 写出 meants.csv ---
    globalSignal = mean(cdata, 1);
    meantsTable = array2table([meantsRaw'; globalSignal; fd']', ...
        'VariableNames', [roiNames, {'globalSignal', 'fd'}]);
    writetable(meantsTable, fullfile(outputDir, 'meants.csv'));

    %% --- 写出 wholemaps.dscalar.nii（91282 行模板空间）---
    mapData = NaN(templateCifti.diminfo{1}.length, numel(roiNames), 'single');
    mapData([idxLh, idxRh], :) = sfcWhole';
    mapNames = strcat('SFC_', roiNames);
    cifti_write_from_template(templateCifti, mapData, ...
        char(fullfile(outputDir, 'wholemaps.dscalar.nii')), 'namelist', mapNames);

    %% --- 写出 sfc.csv ---
    % SFC（raw）与 SFC_mc（scrubbed）各 6 个种子对（上三角），后接头动统计 3 列
    metrics = {sfcRaw, sfcScrubbed};
    prefixes = {'SFC', 'SFC_mc'};
    nPairs = numel(roiNames) * (numel(roiNames) - 1) / 2;
    headers = cell(1, numel(metrics) * nPairs);
    dataRow = nan(1, numel(metrics) * nPairs);
    k = 0;
    for m = 1:numel(metrics)
        for i = 1:numel(roiNames)
            for j = (i + 1):numel(roiNames)
                k = k + 1;
                headers{k} = sprintf('%s_%s_%s', prefixes{m}, roiNames{i}, roiNames{j});
                dataRow(k) = metrics{m}(i, j);
            end
        end
    end

    resultTable = array2table(dataRow, 'VariableNames', headers);
    resultTable.percentpassfs = percentPassFs;
    resultTable.numpassfd = numPassFd;
    resultTable.fd_mean = mean(fd(2:end));   % 首点 fd=0 为伪值，统计时剔除
    writetable(resultTable, fullfile(outputDir, 'sfc.csv'));
end

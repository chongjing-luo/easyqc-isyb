% ============================================================
% 项目:     EasyQC
% 文件名:   calSFC.m
% 作者:     Chongjing Luo
% 功能:     对 ISYB 示例被试（001–005）逐个计算 SFC（种子功能连接），
%           再把各被试的 sfc.csv 汇总写出 SFC/sfc_isyb.csv
% 输入:     <dirDataRoot>/HCP_DIR/<被试>/MNINonLinear/Results/rest/rest_Atlas_s4.dtseries.nii
%           <dirDataRoot>/CCS_DIR/<被试>/rest/rest_mc.1D
% 输出:     <dirDataRoot>/SFC/<被试>_rest01/ 下的
%           sfc.csv、meants.csv、fd.txt、wholemaps.dscalar.nii（已有 sfc.csv 的不重算）
%           <dirDataRoot>/SFC/sfc_isyb.csv（每被试一行，含 fd_median）
%           结果夹名用 <被试>_rest01，与 EasyQC 名单的 easyqcid 一致（rest 记为 run 01）
% 数据依赖: ISYB 示例数据（HCP_DIR 的 dtseries 与 CCS_DIR 的头动文件）
% 代码依赖: cifti-matlab；scripts/idx2index（calc_sfc、calc_sfc_core、calc_sfc_seed_metrics、
%           calc_fd、scrub_by_interp、region_info-new.mat 及第三方 ccs_core_fast4corr）
% 开始日期: 2026-12-22
% 日志:
%   2026-12-22: 初版；ISYB 没有会话层，被试目录即 subses；
%               输入不全的被试只报告，不计算
% ============================================================

%% ====== 路径配置 ======
clc; clear;

% 改成处理数据的文件夹，里面要有 HCP_DIR 和 CCS_DIR
dirDataRoot = '/path/to/data';
% 改成 cifti-matlab 的文件夹
PATHS.CIFTI_MATLAB = '/path/to/cifti-matlab';
dirIdx2index = fullfile(fileparts(mfilename('fullpath')), 'idx2index');
for d = {dirDataRoot, PATHS.CIFTI_MATLAB, dirIdx2index}
    if ~isfolder(d{1}), error('找不到文件夹：%s', d{1}); end
end
dirSfcResult = fullfile(dirDataRoot, 'SFC');

%% ====== 依赖加载 ======
addpath(PATHS.CIFTI_MATLAB);
addpath(dirIdx2index);

%% ====== 列出待算的被试 ======
% CCS_DIR 下的每个被试目录算一个被试
folders = dir(fullfile(dirDataRoot, 'CCS_DIR'));
names = sort(string({folders([folders.isdir] & ~startsWith({folders.name}, '.')).name}));
names = names(:);   % 列向量：table 的每个变量按行对应一个被试
if isempty(names), error('%s 下没有被试目录', fullfile(dirDataRoot, 'CCS_DIR')); end
ciftiFiles = fullfile(dirDataRoot, 'HCP_DIR', names, 'MNINonLinear', 'Results', 'rest', "rest_Atlas_s4.dtseries.nii");
motionFiles = fullfile(dirDataRoot, 'CCS_DIR', names, 'rest', "rest_mc.1D");
outputDirs = fullfile(dirSfcResult, names + "_rest01");
ready = isfile(ciftiFiles) & isfile(motionFiles);
subTable = table(names, ciftiFiles, motionFiles, outputDirs, ready);
fprintf('共发现 %d 个被试，输入齐全 %d 个\n', height(subTable), sum(ready));
if any(~ready)
    fprintf('输入不全、无法计算（%d 个）：%s\n', sum(~ready), strjoin(cellstr(names(~ready)), '  '));
end

%% ====== 计算 SFC ======
% 预加载种子定义，避免循环里重复读 .mat
regionInfo = load(fullfile(dirIdx2index, 'region_info-new.mat'), 'lhAMN', 'rhAMN', 'lhDMN', 'rhDMN');

errMsg = cell(height(subTable), 1);
for i = 1:height(subTable)
    errMsg{i} = '';
    if ~ready(i), continue; end

    % 已有结果不重算
    if isfile(fullfile(outputDirs(i), 'sfc.csv')), continue; end

    % 单个被试出错不中止整批，记下来跑完统一报告
    try
        calc_sfc(ciftiFiles(i), motionFiles(i), outputDirs(i), regionInfo);
        fprintf('已完成 %s\n', names(i));
    catch err
        errMsg{i} = sprintf('%s: %s', names(i), err.message);
    end
end

failed = errMsg(~cellfun('isempty', errMsg));
fprintf('%d 个被试，出错 %d 个\n', sum(ready), numel(failed));
if ~isempty(failed)
    fprintf('%s\n', failed{:});
end

%% ====== 汇总结果 ======
% 每行一个 sfc.csv：name 是结果夹名（<被试>_rest01）
filesSfc = dir(fullfile(dirSfcResult, '*', 'sfc.csv'));
if isempty(filesSfc), error('%s 下没有任何 sfc.csv', dirSfcResult); end
listSfc = struct2table(filesSfc, 'AsArray', true);
[listSfc.folder, listSfc.name] = fileparts(string(listSfc.folder));

% 列名：subses、Subid、run、rest、fd_median，后接 sfc.csv 的各列
subTables = cell(height(listSfc), 1);
for i = 1:height(listSfc)
    % partsRest 拆成 <被试> 和 rest 编号
    partsRest = split(listSfc.name(i), '_rest');

    subTable = table();
    subTable.subses = partsRest(1);
    subTable.Subid = partsRest(1);
    subTable.run = str2double(partsRest(2));
    subTable.rest = listSfc.name(i);

    % 首帧 fd=0 是伪值，不参与中位数统计
    motionFile = fullfile(dirDataRoot, 'CCS_DIR', partsRest(1), 'rest', 'rest_mc.1D');
    fd = calc_fd(motionFile);
    subTable.fd_median = median(fd(2:end));

    subTables{i} = [subTable, readtable(fullfile(listSfc.folder(i), listSfc.name(i), 'sfc.csv'))];
end
tableAll = vertcat(subTables{:});

outCsv = fullfile(dirSfcResult, 'sfc_isyb.csv');
writetable(tableAll, outCsv);
fprintf('已汇总 %d 行写入 %s\n', height(tableAll), outCsv);

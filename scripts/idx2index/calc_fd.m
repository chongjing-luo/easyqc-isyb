function fd = calc_fd(motionFile, outputDir)
%CALC_FD 计算 Power 2012 帧间位移（FD），支持 6 列文本与 fmriprep confounds.tsv
%   motionFile  头动参数文件：
%               - *.tsv（fmriprep desc-confounds_timeseries.tsv）：读取 rot_x..z（弧度）与 trans_x..z（mm）
%               - 其余文本（CCS/HCP 6 列无表头）：前 3 列旋转（度），后 3 列平移（mm）
%   outputDir   可选输出目录；非空时写出 <outputDir>/fd.txt（%.6g）
%   fd          帧间位移列向量（时间点数 x 1，首帧记 0，头半径 50 mm）

    arguments
        motionFile (1,1) string {mustBeFile}
        outputDir (1,1) string = ""
    end

    headRadius = 50;   % Power 2012 通用头半径（mm）

    % --- 读取 6 项头动并统一旋转列到 mm 弧长 ---
    if endsWith(motionFile, '.tsv', 'IgnoreCase', true)
        % fmriprep confounds：rot_* 已是弧度
        opts = detectImportOptions(motionFile, 'FileType', 'text');
        opts.SelectedVariableNames = {'rot_x', 'rot_y', 'rot_z', 'trans_x', 'trans_y', 'trans_z'};
        conf = readtable(motionFile, opts);
        motion = [conf.rot_x * headRadius, conf.rot_y * headRadius, conf.rot_z * headRadius, ...
                  conf.trans_x, conf.trans_y, conf.trans_z];
    else
        % CCS/HCP 6 列无表头文本（容错跳过 '#' 注释行与多余空白）：前 3 列旋转为度
        fid = fopen(motionFile, 'r');
        data = textscan(fid, '%f %f %f %f %f %f', 'CommentStyle', '#', ...
            'MultipleDelimsAsOne', true, 'CollectOutput', true);
        fclose(fid);
        motion = data{1};
        motion(:, 1:3) = motion(:, 1:3) * (pi / 180) * headRadius;
    end

    if size(motion, 1) < 2
        error('文件 %s 至少需要 2 个时间点才能计算 FD', motionFile);
    end

    % --- 逐帧差绝对值求和，首帧记 0 以保持与时间点数一致 ---
    fd = [0; sum(abs(diff(motion)), 2)];

    % --- 可选：落盘 fd.txt（%.6g，与原 dlmwrite precision 6 口径一致）---
    if strlength(outputDir) > 0
        if ~isfolder(outputDir), mkdir(outputDir); end
        fid = fopen(fullfile(outputDir, 'fd.txt'), 'w');
        fprintf(fid, '%.6g\n', fd);
        fclose(fid);
    end
end

function [dataInterp, scrubbingMask] = scrub_by_interp(data, fd, fdThreshold, numTpBefore, numTpAfter)
%SCRUB_BY_INTERP 把 FD 超标的时间点用线性插值替换，返回全长序列和被插值帧的掩码
%   data           原始时间序列（顶点 x 时间）
%   fd             逐时间点的 FD（列向量或行向量），长度等于 data 的列数；NaN 视为未超标
%   fdThreshold    FD 阈值（mm）：fd 大于阈值的时间点被标记，默认 0.5
%   numTpBefore    每个超标帧向前一并标记的帧数，默认 0
%   numTpAfter     每个超标帧向后一并标记的帧数，默认 0
%   dataInterp     处理后的序列（顶点 x 时间）：保留帧不变，被标记帧在前后两个保留帧之间
%                  线性插值；序列两端的被标记帧取最近保留帧的值
%   scrubbingMask  逻辑列向量（时间点数 x 1），true 表示该帧被插值
%   所有帧都被标记时无法插值，直接报错

    arguments
        data {mustBeNumeric}
        fd {mustBeNumeric}
        fdThreshold (1,1) double {mustBeNonnegative} = 0.5
        numTpBefore (1,1) double {mustBeNonnegative, mustBeInteger} = 0
        numTpAfter (1,1) double {mustBeNonnegative, mustBeInteger} = 0
    end

    fd = fd(:);
    nTime = size(data, 2);
    assert(numel(fd) == nTime, 'fd 长度(%d)与时间序列的时间点数(%d)不一致', numel(fd), nTime);

    %% --- 掩码：FD 超标帧及其前后邻居 ---
    % 超标帧号（列）加偏移（行）经隐式扩展得到全部待标记帧号，越界的丢弃
    neighborIdx = find(fd > fdThreshold) + (-numTpBefore:numTpAfter);
    neighborIdx = neighborIdx(neighborIdx >= 1 & neighborIdx <= nTime);
    scrubbingMask = false(nTime, 1);
    scrubbingMask(neighborIdx) = true;

    %% --- 线性插值 ---
    dataInterp = data;
    keepIdx = find(~scrubbingMask);
    if isempty(keepIdx)
        error('所有时间点的 FD 都超过阈值 %g，没有保留帧可用于插值', fdThreshold);
    end

    % 只对保留帧之间的待插值帧做线性插值
    % interp1 沿列插值（每列一条序列），所以传入转置，让行是时间点
    interpIdx = find(scrubbingMask);
    innerIdx = interpIdx(interpIdx > keepIdx(1) & interpIdx < keepIdx(end));
    if ~isempty(innerIdx)
        dataInterp(:, innerIdx) = interp1(keepIdx, data(:, keepIdx)', innerIdx, 'linear')';
    end

    % 钳位：序列两端的待插值帧取最近保留帧的值
    headIdx = interpIdx(interpIdx < keepIdx(1));
    tailIdx = interpIdx(interpIdx > keepIdx(end));
    dataInterp(:, headIdx) = repmat(data(:, keepIdx(1)), 1, numel(headIdx));
    dataInterp(:, tailIdx) = repmat(data(:, keepIdx(end)), 1, numel(tailIdx));
end

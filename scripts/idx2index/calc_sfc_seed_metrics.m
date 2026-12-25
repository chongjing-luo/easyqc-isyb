function [sfc, meants, sfcWhole] = calc_sfc_seed_metrics(cdata, lhAMN, rhAMN, lhDMN, rhDMN)
%CALC_SFC_SEED_METRICS 计算皮层四种子（lhAMN/rhAMN/lhDMN/rhDMN）的 SFC 与全皮层连接图
%   cdata       双侧皮层顶点时间序列（顶点 x 时间），行空间与种子的 .idx59k 一致
%   lhAMN..     四种子结构体（来自 region_info-new.mat，均含字段 idx59k）
%   sfc         4 x 4 Fisher z 相关矩阵，对角线为 Inf，取上三角用
%   meants      四种子平均时间序列（时间 x 4）
%   sfcWhole    4 x 顶点，种子平均时间序列与全皮层的 Fisher z 相关（仅 nargout >= 3 时计算）
%   依赖第三方函数 ccs_core_fast4corr

    % --- 种子平均时间序列：mean(...,1) 得 (1 x 时间)，转置拼为 (时间 x 4) ---
    tsLhAmn = mean(cdata(lhAMN.idx59k, :), 1, 'omitnan');
    tsRhAmn = mean(cdata(rhAMN.idx59k, :), 1, 'omitnan');
    tsLhDmn = mean(cdata(lhDMN.idx59k, :), 1, 'omitnan');
    tsRhDmn = mean(cdata(rhDMN.idx59k, :), 1, 'omitnan');
    meants = [tsLhAmn', tsRhAmn', tsLhDmn', tsRhDmn'];

    % --- SFC：种子平均时间序列两两相关，Fisher z ---
    sfc = atanh(ccs_core_fast4corr(meants, meants));
    if nargout >= 3
        sfcWhole = atanh(ccs_core_fast4corr(meants, cdata'));
    end
end

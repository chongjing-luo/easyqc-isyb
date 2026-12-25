%% Compute Pair-correlation between two sample matrices.
function R = ccs_core_fast4corr(X,Y)
% INPUTS:
%   X - nxp1 sample matrix, n is the number of samples and p1 is the number
%       of random variables;
%   Y - nxp2 sample matrix, n is the number of samples and p2 is the number
%       of random variables;
% OUTPUTS:
%   R - p1xp2 sample correlation matrix.
% AUTHOR:
%   Xi-Nian Zuo, Ph.D. of Applied Mathematics
%   Institute of Psychology, Chinese Academy of Sciences.
%   National Lab, Beijing Normal University
%   Emails: xinian.zuo@bnu.edu.cn & zuoxn@psych.ac.cn
%   Website: zuoxinian.github.io & deepneuro.bnu.edu

[numSamp1,~] = size(X); % n*p1
[numSamp2,~] = size(Y); % n*p2

if (numSamp1 ~= numSamp2)
    disp('The two matices must have the same size of rows!')
else
    X = (X - repmat(mean(X), numSamp1, 1))./repmat(std(X, 0, 1), numSamp1, 1);
    Y = (Y - repmat(mean(Y), numSamp1, 1))./repmat(std(Y, 0, 1), numSamp1, 1);
    R = X' * Y / (numSamp1 - 1);
    R(isnan(R)) = 0; %exclude some positions with round errors.
end
% R(abs(R)>=1)=1; R = roundn(R,-6); R(R(:)>1-1e-6) = 1-1e-6;
% 钳位到 ±(1-1e-6)，正负两侧都做并保留符号，完全相关或完全反相关时 atanh 才不会得到 ±Inf。
% 原写法 R(abs(R)>=1)=1 会把 -1 也写成 +1，而且只钳了正侧
R = roundn(R,-6); R = max(min(R, 1-1e-6), -(1-1e-6));
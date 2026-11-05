%%============================================================================
%% tone_plot.m —— AD9361 单音 IQ 时域/频域绘图 (tone_capture.tcl 采集数据)
%%
%% <b>功能</b>: 读取 ILA 采集的 cap_0xXX.csv (12bit 有符号 IQ, HEX), 对每个 delay 点
%%             生成时域图 (I/Q 波形) 与频域图 (复数 FFT 幅度谱 dB), 共 2 图/点。
%%
%% <b>输入</b>: capDir —— 采集目录 (可选, 默认自动取最新 reports/tone_cap_*)
%% <b>输出</b>: <capDir>/time_0xXX.png, <capDir>/freq_0xXX.png
%%
%% <b>用法</b>: matlab -batch "cd('<工程>/scripts'); tone_plot"
%%             matlab -batch "cd('<工程>/scripts'); capDir='<目录>'; tone_plot"
%%
%% @author  Collus Wang, WorkBuddy-GLM-5.3
%% @date    2026-11-04
%% @remark  遵循 Q/STD-GLZD-YF-02-2018 V1.1 编码规范;
%%          数据为硬件 ILA 真实采集 (ch1_adc_i/q), 无任何模拟值
%%============================================================================

%---- 调试标志 ----------------------------------------------------------------
debugFlag = false;                          % true 时打印原始样本与中间量

%---- 输入校验 ----------------------------------------------------------------
if ~exist('capDir', 'var') || isempty(capDir) || ~isfolder(capDir)
    projRoot = fileparts(fileparts(mfilename('fullpath')));
    repDir   = fullfile(projRoot, 'reports');
    capDirs  = repDirsIf(repDir, 'tone_cap_*');
    if isempty(capDirs)
        error('tone_plot:noData', '未找到采集目录, 请先运行 tone_capture.tcl (或指定 capDir)');
    end
    [~, idxNewest] = max([capDirs.datenum]);
    capDir = fullfile(repDir, capDirs(idxNewest).name);
end
fprintf('采集目录: %s\n', capDir);

%---- 参数提取 ----------------------------------------------------------------
paramFS     = 50e6;                         % Rx 采样率 (Hz)
paramToneHz = 3.125e6;                      % BIST 单音频率 (Hz)
metaFile    = fullfile(capDir, 'scan_meta.txt');
if isfile(metaFile)                          % meta 存在则以 meta 为准
    metaLines = regexp(fileread(metaFile), '\r?\n', 'split');
    for mL = 1:numel(metaLines)
        kv = regexp(strtrim(metaLines{mL}), '\s+', 'split');
        if numel(kv) == 2
            if strcmp(kv{1}, 'fs_hz'),        paramFS     = str2double(kv{2}); end
            if strcmp(kv{1}, 'tone_freq_hz'), paramToneHz = str2double(kv{2}); end
        end
    end
end
fprintf('Fs = %.0f MHz, 单音 = %.3f MHz\n', paramFS/1e6, paramToneHz/1e6);

%---- 主流程 ------------------------------------------------------------------
capFiles = dir(fullfile(capDir, 'cap_0x*.csv'));
if isempty(capFiles)
    error('tone_plot:noFile', '目录中无 cap_0x*.csv: %s', capDir);
end

for k = 1:numel(capFiles)
    csvPath = fullfile(capDir, capFiles(k).name);
    tok     = regexp(capFiles(k).name, 'cap_0[xX]([0-9A-Fa-f]+)\.csv', 'tokens', 'once');
    delayTag = ['0x' upper(tok{1})];         % 统一为 0x + 大写十六进制

    %---- 数据解析 (12bit 有符号 HEX) ----
    [iData, qData] = ParseIlaCsv(csvPath);
    nSmp    = min([numel(iData), numel(qData), 1024]);
    iData   = double(iData(1:nSmp));
    qData   = double(qData(1:nSmp));
    if debugFlag
        fprintf('[dbg] %s: n=%d, I[1:8]=%s\n', delayTag, nSmp, mat2str(iData(1:8)));
    end

    %---- 时域图: 上=前128点 I/Q 细节, 下=全程 I ----
    figTime = figure('Visible', 'off', 'Color', 'w', 'Position', [80 80 900 640]);
    nZoom   = min(128, nSmp);
    tZoomUs = (0:nZoom-1) / paramFS * 1e6;
    tAllUs  = (0:nSmp-1) / paramFS * 1e6;

    subplot(2, 1, 1);
    plot(tZoomUs, iData(1:nZoom), 'b-', 'LineWidth', 1.2); hold on;
    plot(tZoomUs, qData(1:nZoom), 'r-', 'LineWidth', 1.2); hold off;
    grid on;
    xlabel('时间 (\mus)'); ylabel('幅度 (LSB)');
    title(sprintf('时域 (前 %d 点) —— delay = %s   蓝=I  红=Q', nZoom, delayTag));
    legend('I', 'Q', 'Location', 'northeast');

    subplot(2, 1, 2);
    plot(tAllUs, iData, 'b-', 'LineWidth', 0.8);
    grid on;
    xlabel('时间 (\mus)'); ylabel('幅度 (LSB)');
    title(sprintf('时域 (全程 %d 点, I 通道)', nSmp));

    pngTime = fullfile(capDir, sprintf('time_%s.png', delayTag));
    exportgraphics(figTime, pngTime, 'Resolution', 130);
    close(figTime);
    fprintf('  %s -> %s\n', delayTag, pngTime);

    %---- 频域图: 复数 FFT 幅度谱 (dB, 归一化) ----
    xSmp   = (iData - mean(iData)) + 1i * (qData - mean(qData));
    xSpec  = fft(xSmp);
    halfN  = floor(nSmp / 2);
    magAbs = abs(xSpec(1:halfN));
    magDb  = 20 * log10(magAbs / max(magAbs) + eps);
    fAxisM = (0:halfN-1) * (paramFS / nSmp) / 1e6;

    [pkMag, pkIdx] = max(magAbs(2:halfN));      % 跳过直流找主峰
    pkIdx  = pkIdx + 1;
    pkFreq = (pkIdx - 1) * (paramFS / nSmp);
    sigPow = magAbs(pkIdx)^2;
    allPow = sum(magAbs.^2) - magAbs(1)^2;
    snrDb  = 10 * log10(sigPow / max(allPow - sigPow, eps));

    figFreq = figure('Visible', 'off', 'Color', 'w', 'Position', [80 80 900 480]);
    plot(fAxisM, magDb, 'b-', 'LineWidth', 0.9); hold on;
    xline(paramToneHz/1e6, 'k--', 'LineWidth', 1);
    plot(pkFreq/1e6, magDb(pkIdx), 'ro', 'MarkerFaceColor', 'r'); hold off;
    grid on;
    xlim([0 paramFS/2e6]); ylim([-100 2]);
    xlabel('频率 (MHz)'); ylabel('幅度 (dB, 归一化)');
    title(sprintf('频域 —— delay = %s   峰值 %.3f MHz   SNR %.1f dB', delayTag, pkFreq/1e6, snrDb));
    legend('频谱', '理论单音 3.125MHz', '峰值', 'Location', 'southwest');

    pngFreq = fullfile(capDir, sprintf('freq_%s.png', delayTag));
    exportgraphics(figFreq, pngFreq, 'Resolution', 130);
    close(figFreq);
    fprintf('  %s -> %s\n', delayTag, pngFreq);

    fprintf('  %s 摘要: 峰值 = %.3f MHz (期望 %.3f), SNR = %.1f dB, RMS(I) = %.1f LSB\n', ...
            delayTag, pkFreq/1e6, paramToneHz/1e6, snrDb, rms(iData));
end

fprintf('完成: %d 个 delay 点, 共 %d 张图\n', numel(capFiles), 2*numel(capFiles));

%%----------------------------------------------------------------------------
%% repDirsIf —— 目录存在则列出子目录, 否则返回空 (兼容 dir 用法)
%%----------------------------------------------------------------------------
function d = repDirsIf(dirPath, pattern)
    if isfolder(dirPath)
        d = dir(fullfile(dirPath, pattern));
        d = d([d.isdir]);
    else
        d = struct('name', {}, 'datenum', {});
    end
end

%%----------------------------------------------------------------------------
%% ParseIlaCsv —— 解析 Vivado ILA 导出的 CSV, 取 ch1_adc_i/q 列 (12bit 有符号)
%%   输入: csvPath  ILA CSV 文件路径
%%   输出: iData / qData  double 列向量
%%   格式: 行1=列名, 行2=Radix, 行3起=数据 (HEX)
%%----------------------------------------------------------------------------
function [iData, qData] = ParseIlaCsv(csvPath)
    allLines = regexp(fileread(csvPath), '\r?\n', 'split');
    allLines = allLines(~cellfun(@isempty, allLines));
    if numel(allLines) < 3
        error('tone_plot:badCsv', 'CSV 行数不足: %s', csvPath);
    end
    hdrCols = regexp(allLines{1}, ',', 'split');
    idxI = find(contains(hdrCols, 'ch1_adc_i'), 1);
    idxQ = find(contains(hdrCols, 'ch1_adc_q'), 1);
    if isempty(idxI) || isempty(idxQ)
        error('tone_plot:badCsv', 'CSV 未找到 ch1_adc_i/q 列: %s', csvPath);
    end

    nRow = numel(allLines) - 2;               % 去掉列名与 Radix 行
    iData = nan(nRow, 1);
    qData = nan(nRow, 1);
    for r = 1:nRow
        cols = regexp(allLines{r+2}, ',', 'split');
        if numel(cols) < max(idxI, idxQ)
            continue;
        end
        iData(r) = HexToSigned12(cols{idxI});
        qData(r) = HexToSigned12(cols{idxQ});
    end
    iData = iData(~isnan(iData));
    qData = qData(~isnan(qData));
end

%%----------------------------------------------------------------------------
%% HexToSigned12 —— 12bit 十六进制字符串转有符号整数
%%----------------------------------------------------------------------------
function v = HexToSigned12(s)
    v = NaN;
    s = strtrim(s);
    if isempty(s)
        return;
    end
    x = hex2dec(s);
    if x >= 2048
        x = x - 4096;
    end
    v = x;
end

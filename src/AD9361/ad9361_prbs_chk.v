`timescale 1ns / 1ps
//==============================================================================
// Module Name : ad9361_prbs_chk
// Description : AD9361 BIST PRBS 自同步校验器 + 饱和误码计数
//
//               算法来源 (2026-11-03 上板实测数据反推, 非 ADI 文档公式):
//               1) 接收 16bit 字拼接  : W = {I[11:0], brfn(Q)[3:0]}
//                  = 串行序列的连续 16bit 窗口 (MSB=最旧, LSB=最新), 逐拍滑动 1bit
//                  (Q 通道线序为位反序, 且携带 4 拍后的窗口: revQ[n] = I[n+4])
//               2) 实测序列满足度-17 线性递推 (1022/1022 样本验证):
//                  b[m] = b[m-1] ^ b[m-2] ^ b[m-4] ^ b[m-5] ^ b[m-17]
//                  即下一拍新位预测: W'[0] = W[0]^W[1]^W[3]^W[4]^Wprev[15]
//                  (注: 与 ADI axi_ad9361_rx_pnmon 的 pn0fn 16bit 奇偶公式不符,
//                   实测芯片行为以数据为准)
//               3) I/Q 帧格式交叉校验  : I[7:0] == brfn(Q)[11:4] (对齐恒等式)
//               4) 自同步: 预测为接收数据的纯函数, 单比特错误约 17 拍后自动重同步
//
//               i_chk_en  = 0 时误码不计数(正常业务态, 不影响原功能)
//               i_chk_clr = 1 时清零误码计数并强制重新同步
//               o_oos     = 持续误码失锁指示(连续 MISS_TH 拍失配)
//               o_lock    = 连续 SYNC_TH 拍匹配后置位
//
// @author      Collus Wang, WorkBuddy-GLM
// @date        2026-10-30
// @revision    0.02 2026-11-03 预测函数修正: 上板数据反推的度-17 递推
//                   替换 ADI pn0fn 16bit 奇偶 (实测该公式与芯片实际序列不符)
//              0.01 文件创建
//==============================================================================

module ad9361_prbs_chk
    (
        input                                     i_clk_smp                    ,   // 采样时钟 50MHz
        input                                     i_rst_smp                    ,   // 复位, 高有效

        input                                     i_chk_clr                    ,   // 误码计数清零+强制重同步
        input                                     i_chk_en                     ,   // 误码计数使能

        input                 [11   : 0]          i_data_i                     ,   // 本通道 I 数据(解交织后)
        input                 [11   : 0]          i_data_q                     ,   // 本通道 Q 数据(解交织后)

        output          reg   [31   : 0]          o_err_cnt                    ,   // 饱和式误码计数
        output          wire                      o_oos                        ,   // 失锁指示
        output          reg                       o_lock                       ,   // 同步指示
        output          wire                      o_iq_match                       // I/Q 帧格式交叉校验
    );

//==============================================================================
//                          参数与局部信号
//==============================================================================

    localparam      [3   : 0]         SYNC_TH                         = 4'd8   ;   // 连续匹配拍数 -> 锁定
    localparam      [3   : 0]         MISS_TH                         = 4'd8   ;   // 连续失配拍数 -> 失锁

    reg             [15  : 0]         r_wprev                        ;   // 上一拍接收字(度-17 递推需其 MSB)
    reg             [15  : 0]         r_expect                       ;   // 本拍预期接收字
    reg             [3   : 0]          r_good_cnt                      ;
    reg             [3   : 0]          r_miss_cnt                      ;
    reg                                  r_oos                           ;

//==============================================================================
//                          函数: 位反序
//==============================================================================

    // 12bit 位反序
    function        [11  : 0]         brfn;
        input       [11  : 0]         din;
        begin
            brfn    = {din[0], din[1], din[2], din[3], din[4], din[5],
                       din[6], din[7], din[8], din[9], din[10], din[11]};
        end
    endfunction

//==============================================================================
//                          接收字拼接 / 度-17 预测 / 交叉校验
//==============================================================================

    wire            [11  : 0]         w_q_rev                         = brfn(i_data_q);
    wire            [15  : 0]         w_recv16                        = {i_data_i, w_q_rev[3:0]};

    // 度-17 递推的下一拍新位预测: W[0]^W[1]^W[3]^W[4]^Wprev[15]
    wire                                w_newbit                        = w_recv16[0] ^ w_recv16[1] ^
                                                                           w_recv16[3] ^ w_recv16[4] ^
                                                                           r_wprev[15]                  ;
    wire            [15  : 0]         w_expect                        = {w_recv16[14:0], w_newbit};

    assign  o_iq_match                 = (i_data_i[7:0] == w_q_rev[11:4]);
    assign  o_oos                      = r_oos;

//==============================================================================
//                          自同步校验与误码计数
//==============================================================================

    wire                                w_match                         = (w_recv16 == r_expect);

    always @(posedge i_clk_smp)
    begin
        if (i_rst_smp || i_chk_clr) begin
            r_wprev       <= 16'h0000;
            r_expect      <= 16'h0000;
            r_good_cnt    <= 4'd0;
            r_miss_cnt    <= 4'd0;
            r_oos         <= 1'b1;
            o_lock        <= 1'b0;
            o_err_cnt     <= 32'd0;
        end
        else begin
            // 预测为接收数据纯函数(自同步, 无需 seed)
            r_wprev       <= w_recv16;
            r_expect      <= w_expect;
            o_lock        <= ~r_oos;

            if (w_match) begin
                r_miss_cnt     <= 4'd0;
                if (r_oos) begin
                    if (r_good_cnt == SYNC_TH - 1) begin
                        r_oos      <= 1'b0;
                        r_good_cnt <= 4'd0;
                    end
                    else begin
                        r_good_cnt <= r_good_cnt + 1'b1;
                    end
                end
                else begin
                    r_good_cnt <= 4'd0;
                end
            end
            else begin
                r_good_cnt     <= 4'd0;
                if (~r_oos) begin
                    // 锁定态失配: 误码计数(饱和)
                    if (i_chk_en && ~o_err_cnt[31])
                        o_err_cnt <= o_err_cnt + 1'b1;
                    if (r_miss_cnt == MISS_TH - 1)
                        r_oos      <= 1'b1;
                    else
                        r_miss_cnt <= r_miss_cnt + 1'b1;
                end
            end
        end
    end

endmodule

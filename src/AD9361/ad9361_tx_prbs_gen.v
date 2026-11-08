`timescale 1ns / 1ps
//==============================================================================
// Module Name : ad9361_tx_prbs_gen
// Description : AD9361 TX 侧 PRBS 发生器 (度-17 自同步码型, 与 RX 校验器配对)
//
//               用途: TX delay (寄存器 0x007) 扫描。FPGA 生成确定性 PRBS 码型
//               送 AD9361 TX 数据口, 芯片配置内部数字回环 (0x3F5 D0=1) 后, RX 侧
//               用现有 ad9361_prbs_chk.v 自同步校验器直接校验 (BER=0 即 PASS)。
//
//               码型设计 (与 ad9361_prbs_chk 的实测字序严格一致):
//               1) 串行序列 b[m] 满足度-17 线性递推 (与校验器预测公式一致):
//                  b[m] = b[m-1] ^ b[m-2] ^ b[m-4] ^ b[m-5] ^ b[m-17]
//               2) I/Q 字按 AD9361 BIST 专有字序打包 (窗口 MSB=最旧):
//                  I[m] = {b(m-15), b(m-14), ..., b(m-4)}   12bit 窗口, 末端 b(m-4)
//                  Q[m] = bitrev(I[m+4])                    4 拍后窗口的位反序
//               3) 由此满足校验器的全部结构:
//                  W = {I[11:0], brfn(Q)[3:0]} = 16bit 滑动窗口, 逐拍滑 1bit
//                  I[7:0] == brfn(Q)[11:4]    (o_iq_match 恒等式)
//               4) 输出经一级寄存, I/Q 相对时序关系不变 (校验器自同步, 不在乎
//                  绝对延迟, 只在乎 I/Q 间的 4 拍超前关系与递推结构)
//
// @author      Collus Wang, WorkBuddy-均衡
// @date        2026-11-06
// @remark      0.02 修正 LFSR 移位方向 (新位须进 r_hist[16], 否则字序颠倒),
//                  XSim 闭环 T1/T2/T3 全部通过
//              0.01 文件创建
//              配套仿真: ad9361_tb_tx_prbs.v (gen -> chk 闭环 0 误码验证)
//==============================================================================

module ad9361_tx_prbs_gen
    (
        input                                     i_clk                         ,   // 采样时钟 50MHz (i_clk_smp 域)
        input                                     i_rst                         ,   // 复位, 高有效

        output          reg   [11   : 0]          o_dac_i                       ,   // I 数据 (12bit, BIST 字序)
        output          reg   [11   : 0]          o_dac_q                           // Q 数据 (12bit, BIST 字序)
    );

//==============================================================================
//                          参数与局部信号
//==============================================================================

    localparam        [16  : 0]         SEED                            = 17'h0A541  ;   // 非零种子(度-17)

    reg             [16  : 0]         r_hist                         ;   // 串行历史: r_hist[16]=最新位 b(m), r_hist[k]=b(m-16+k)

//==============================================================================
//                          函数: 12bit 位反序
//==============================================================================

    function        [11  : 0]         brfn;
        input       [11  : 0]         din;
        begin
            brfn    = {din[0], din[1], din[2], din[3], din[4], din[5],
                       din[6], din[7], din[8], din[9], din[10], din[11]};
        end
    endfunction

//==============================================================================
//                          度-17 串行 LFSR
//==============================================================================

    // b(m+1) = b(m) ^ b(m-1) ^ b(m-3) ^ b(m-4) ^ b(m-16)
    //        = r_hist[16] ^ r_hist[15] ^ r_hist[13] ^ r_hist[12] ^ r_hist[0]
    wire                                w_newbit                        = r_hist[16] ^ r_hist[15] ^
                                                                           r_hist[13] ^ r_hist[12] ^
                                                                           r_hist[0]                   ;

    always @(posedge i_clk)
    begin
        if (i_rst)
            r_hist    <= SEED;
        else
            r_hist    <= {w_newbit, r_hist[16:1]};   // 新位进 [16], 旧位向 [0] 方向移
    end

//==============================================================================
//                          I/Q 字打包 (BIST 字序)
//==============================================================================

    // I[m] = {b(m-15), ..., b(m-4)} = {r_hist[1], r_hist[2], ..., r_hist[12]}
    // Q[m] = bitrev(I[m+4]) = {b(m), b(m-1), ..., b(m-11)} = {r_hist[16], r_hist[15], ..., r_hist[5]}
    //       (Q 为 4 拍后窗口的位反序: Q[m][j] = b(m-11+j) = I[m+4][11-j])
    wire            [11  : 0]         w_i_word                        = {r_hist[1],  r_hist[2],  r_hist[3],  r_hist[4],
                                                                           r_hist[5],  r_hist[6],  r_hist[7],  r_hist[8],
                                                                           r_hist[9],  r_hist[10], r_hist[11], r_hist[12]};

    wire            [11  : 0]         w_q_word                        = {r_hist[16], r_hist[15], r_hist[14], r_hist[13],
                                                                           r_hist[12], r_hist[11], r_hist[10], r_hist[9],
                                                                           r_hist[8],  r_hist[7],  r_hist[6],  r_hist[5]};

    always @(posedge i_clk)
    begin
        if (i_rst) begin
            o_dac_i    <= 12'b0;
            o_dac_q    <= 12'b0;
        end
        else begin
            o_dac_i    <= w_i_word;
            o_dac_q    <= w_q_word;
        end
    end

endmodule

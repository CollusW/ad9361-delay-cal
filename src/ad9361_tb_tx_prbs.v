`timescale 1ns / 1ps
//==============================================================================
// Module Name : ad9361_tb_tx_prbs
// Description : ad9361_tx_prbs_gen 与 ad9361_prbs_chk 的闭环仿真
//
//               验证项:
//               T1) 干净通路: 校验器锁定 + 误码 0 + iq_match 恒 1
//               T2) 单拍注入误码: 误码计数器能检出 (>=1)
//               T3) 清零重同步: clr 后可重新锁定且误码归 0
//
//               自检式 testbench, 全部通过打印 TB_PASS, 任一失败 $fatal。
//
// @author      Collus Wang, WorkBuddy-均衡
// @date        2026-11-06
// @remark      0.01 文件创建 (XSim 2019.1 独立运行, 不依赖工程)
//==============================================================================

module ad9361_tb_tx_prbs;

    reg                                  clk                             ;
    reg                                  rst                             ;
    reg                                  chk_clr                         ;
    reg                                  chk_en                          ;
    reg                                  err_inj                         ;

    wire            [11  : 0]            dac_i                           ;
    wire            [11  : 0]            dac_q                           ;
    wire            [11  : 0]            rx_i                            ;
    wire            [11  : 0]            rx_q                            ;

    wire            [31  : 0]            err_cnt                         ;
    wire                                  oos                             ;
    wire                                  lock                            ;
    wire                                  iqm                             ;

    integer                              i                               ;
    integer                              fail_cnt                        ;

    //----------------------------------------------------------------------
    // 时钟 50MHz
    //----------------------------------------------------------------------
    initial clk = 1'b0;
    always #10 clk = ~clk;

    //----------------------------------------------------------------------
    // 误码注入 (模拟回环链路单 bit 错误)
    //----------------------------------------------------------------------
    assign rx_i    = err_inj ? (dac_i ^ 12'h001) : dac_i;
    assign rx_q    = dac_q;

    //----------------------------------------------------------------------
    // DUT: 生成器 + 校验器闭环 (理想通路)
    //----------------------------------------------------------------------
    ad9361_tx_prbs_gen
    u_gen
    (
        .i_clk                              ( clk                           ),
        .i_rst                              ( rst                           ),
        .o_dac_i                            ( dac_i                         ),
        .o_dac_q                            ( dac_q                         )
    );

    ad9361_prbs_chk
    u_chk
    (
        .i_clk_smp                          ( clk                           ),
        .i_rst_smp                          ( rst                           ),
        .i_chk_clr                          ( chk_clr                       ),
        .i_chk_en                           ( chk_en                        ),
        .i_data_i                           ( rx_i                          ),
        .i_data_q                           ( rx_q                          ),
        .o_err_cnt                          ( err_cnt                       ),
        .o_oos                              ( oos                           ),
        .o_lock                             ( lock                          ),
        .o_iq_match                         ( iqm                           )
    );

    //----------------------------------------------------------------------
    // 测试流程
    //----------------------------------------------------------------------
    initial begin
        fail_cnt   = 0;
        rst        = 1'b1;
        chk_clr    = 1'b1;
        chk_en     = 1'b0;
        err_inj    = 1'b0;

        repeat (10) @(posedge clk);
        rst        = 1'b0;
        chk_clr    = 1'b0;
        chk_en     = 1'b1;

        //---- T1: 干净通路 2000 拍 ----
        for (i = 0; i < 2000; i = i + 1) @(posedge clk);
        #1;
        if (lock !== 1'b1) begin
            $display("[T1-FAIL] 校验器未锁定: lock=%b oos=%b", lock, oos);
            fail_cnt = fail_cnt + 1;
        end
        if (err_cnt !== 32'd0) begin
            $display("[T1-FAIL] 干净通路误码非 0: err_cnt=%0d", err_cnt);
            fail_cnt = fail_cnt + 1;
        end
        if (iqm !== 1'b1) begin
            $display("[T1-FAIL] iq_match 恒等式不成立");
            fail_cnt = fail_cnt + 1;
        end
        if (fail_cnt == 0)
            $display("[T1-PASS] lock=1 err_cnt=0 iq_match=1");

        //---- T2: 单拍注入误码 ----
        @(posedge clk);
        err_inj    = 1'b1;
        @(posedge clk);
        err_inj    = 1'b0;
        for (i = 0; i < 100; i = i + 1) @(posedge clk);
        #1;
        if (err_cnt == 32'd0) begin
            $display("[T2-FAIL] 注入误码未被检出");
            fail_cnt = fail_cnt + 1;
        end
        else
            $display("[T2-PASS] 注入误码已检出: err_cnt=%0d", err_cnt);

        //---- T3: 清零重同步 ----
        chk_clr    = 1'b1;
        repeat (2) @(posedge clk);
        chk_clr    = 1'b0;
        for (i = 0; i < 2000; i = i + 1) @(posedge clk);
        #1;
        if (lock !== 1'b1) begin
            $display("[T3-FAIL] 清零后无法重新锁定");
            fail_cnt = fail_cnt + 1;
        end
        if (err_cnt !== 32'd0) begin
            $display("[T3-FAIL] 重同步后误码非 0: err_cnt=%0d", err_cnt);
            fail_cnt = fail_cnt + 1;
        end
        if (fail_cnt == 0)
            $display("[T3-PASS] 重同步 lock=1 err_cnt=0");

        //---- 结论 ----
        if (fail_cnt == 0) begin
            $display("TB_PASS");
            $finish;
        end
        else begin
            $fatal(1, "TB_FAIL: %0d 项失败", fail_cnt);
        end
    end

endmodule

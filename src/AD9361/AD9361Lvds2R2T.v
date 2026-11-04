`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2020/05/07 10:08:50
// Design Name: 
// Module Name: AD9361Lvds2R2T
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module AD9361Lvds2R2T
    (
        input                                     i_clk_data                    ,
        input                                     i_rst_data                    ,

        input                                     i_clk_smp                     ,
        input                                     i_rst_smp                     ,
        
        //  ADC
        
        input                                     i_rx_frame_p                  ,
        input                                     i_rx_frame_n                  ,

        input                 [5   : 0]           i_rx_din_p                    ,
        input                 [5   : 0]           i_rx_din_n                    ,
        
        output      reg       [11  : 0]           o_ch1_rx_data_i               ,
        output      reg       [11  : 0]           o_ch1_rx_data_q               ,

        output      reg       [11  : 0]           o_ch2_rx_data_i               ,
        output      reg       [11  : 0]           o_ch2_rx_data_q               ,
        
        //  DAC
        
        output                                    o_fb_clk_p                    ,
        output                                    o_fb_clk_n                    ,

        output                                    o_tx_frame_p                  ,
        output                                    o_tx_frame_n                  ,

        input                 [11  : 0]           i_ch1_tx_data_i               ,
        input                 [11  : 0]           i_ch1_tx_data_q               ,

        input                 [11  : 0]           i_ch2_tx_data_i               ,
        input                 [11  : 0]           i_ch2_tx_data_q               ,

        output                [5   : 0]           o_tx_dout_p                   ,
        output                [5   : 0]           o_tx_dout_n
    );
    
    genvar                              i                                       ;
    
/***********************************************************************************************************************
*
*                                          rx --> adc
*
***********************************************************************************************************************/
    
    wire                                rx_frame                                ;
    
    IBUFDS #(
        .DIFF_TERM                      ( "TRUE"                                ),  // Differential Termination
        .IBUF_LOW_PWR                   ( "FALSE"                               ),  // Low power="TRUE", Highest performance="FALSE" 
        .IOSTANDARD                     ( "LVDS"                                )   // Specify the input I/O standard
    ) 
    IBUFDS_FRAME
    (
        .O                              ( rx_frame                              ),  // Buffer output
        .I                              ( i_rx_frame_p                          ),  // Diff_p buffer input (connect directly to top-level port)
        .IB                             ( i_rx_frame_n                          )   // Diff_n buffer input (connect directly to top-level port)
    );
    
    wire            [5   : 0]           rx_din                                  ;
    
    generate 
        for(i=0;i<=5;i=i+1) begin
            IBUFDS #(
                .DIFF_TERM                      ( "TRUE"                                ),  // Differential Termination
                .IBUF_LOW_PWR                   ( "FALSE"                               ),  // Low power="TRUE", Highest performance="FALSE" 
                .IOSTANDARD                     ( "LVDS"                                )   // Specify the input I/O standard
            ) 
            IBUFDS_DATA 
            (
                .O                              ( rx_din[i]                             ),  // Buffer output
                .I                              ( i_rx_din_p[i]                         ),  // Diff_p buffer input (connect directly to top-level port)
                .IB                             ( i_rx_din_n[i]                         )   // Diff_n buffer input (connect directly to top-level port)
            );
        end
    endgenerate
    
    wire            [5   : 0]           rx_din_l                                ;
    wire            [5   : 0]           rx_din_h                                ;
    
    generate 
        for(i=0;i<=5;i=i+1) begin
            IDDR #(
                .DDR_CLK_EDGE           ( "SAME_EDGE"                           ), // "OPPOSITE_EDGE", "SAME_EDGE" or "SAME_EDGE_PIPELINED" 
                .INIT_Q1                ( 1'b0                                  ), // Initial value of Q1: 1'b0 or 1'b1
                .INIT_Q2                ( 1'b0                                  ), // Initial value of Q2: 1'b0 or 1'b1
                .SRTYPE                 ( "SYNC"                                )  // Set/Reset type: "SYNC" or "ASYNC" 
            )
            IDDR_HL
            (
                .Q1                     ( rx_din_l[i]                           ), // 1-bit output for positive edge of clock 
                .Q2                     ( rx_din_h[i]                           ), // 1-bit output for negative edge of clock
                .C                      ( i_clk_data                            ), // 1-bit clock input
                .CE                     ( 1'b1                                  ), // 1-bit clock enable input
                .D                      ( rx_din[i]                             ), // 1-bit DDR data input
                .R                      ( i_rst_data                            ), // 1-bit reset
                .S                      ( 1'b0                                  )  // 1-bit set
            );
        end
    endgenerate

    reg                                 ch1_rx_data_flag                        ;
    reg                                 ch2_rx_data_flag                        ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_rx_data_flag <= 1'b0;
            ch2_rx_data_flag <= 1'b0;
        end
        else begin
            if(rx_frame) begin
                ch1_rx_data_flag <= ~ch1_rx_data_flag;
                ch2_rx_data_flag <= 1'b0;
            end
            else begin
                ch2_rx_data_flag <= ~ch2_rx_data_flag;
                ch1_rx_data_flag <= 1'b0;
            end
        end
    end
    
    reg                                 rx_frame_d                              ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            rx_frame_d <= 1'b0;
        end
        else begin
            rx_frame_d <= rx_frame;
        end
    end
    
    reg             [5   : 0]           ch1_rx_data_i_l                         ;
    reg             [5   : 0]           ch1_rx_data_i_h                         ;
    reg             [5   : 0]           ch1_rx_data_q_l                         ;
    reg             [5   : 0]           ch1_rx_data_q_h                         ;
    reg             [5   : 0]           ch2_rx_data_i_l                         ;
    reg             [5   : 0]           ch2_rx_data_i_h                         ;
    reg             [5   : 0]           ch2_rx_data_q_l                         ;
    reg             [5   : 0]           ch2_rx_data_q_h                         ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_rx_data_i_l <= 6'b0;
            ch1_rx_data_i_h <= 6'b0;
            ch1_rx_data_q_l <= 6'b0;
            ch1_rx_data_q_h <= 6'b0;
            ch2_rx_data_i_l <= 6'b0;
            ch2_rx_data_i_h <= 6'b0;
            ch2_rx_data_q_l <= 6'b0;
            ch2_rx_data_q_h <= 6'b0;
        end
        else begin
            if(rx_frame_d) begin
                if(ch1_rx_data_flag) begin
                    ch1_rx_data_i_h <= rx_din_h;
                    ch1_rx_data_q_h <= rx_din_l;
                end
                else begin
                    ch1_rx_data_i_l <= rx_din_h;
                    ch1_rx_data_q_l <= rx_din_l;
                end
            end
            else begin
                if(ch2_rx_data_flag) begin
                    ch2_rx_data_i_h <= rx_din_h;
                    ch2_rx_data_q_h <= rx_din_l;
                end
                else begin
                    ch2_rx_data_i_l <= rx_din_h;
                    ch2_rx_data_q_l <= rx_din_l;
                end
            end
        end
    end
    
    reg             [5   : 0]           ch1_rx_data_i_h_d                       ;
    reg             [5   : 0]           ch1_rx_data_q_h_d                       ;
    reg             [5   : 0]           ch2_rx_data_i_h_d                       ;
    reg             [5   : 0]           ch2_rx_data_q_h_d                       ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_rx_data_i_h_d <= 6'b0;
            ch1_rx_data_q_h_d <= 6'b0;
            ch2_rx_data_i_h_d <= 6'b0;
            ch2_rx_data_q_h_d <= 6'b0;
        end
        else begin
            ch1_rx_data_i_h_d <= ch1_rx_data_i_h;
            ch1_rx_data_q_h_d <= ch1_rx_data_q_h;
            ch2_rx_data_i_h_d <= ch2_rx_data_i_h;
            ch2_rx_data_q_h_d <= ch2_rx_data_q_h;
        end
    end
    
    reg             [11  : 0]           ch1_rx_data_i                           ;
    reg             [11  : 0]           ch1_rx_data_q                           ;
    reg             [11  : 0]           ch2_rx_data_i                           ;
    reg             [11  : 0]           ch2_rx_data_q                           ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_rx_data_i <= 12'b0;
            ch1_rx_data_q <= 12'b0;
            ch2_rx_data_i <= 12'b0;
            ch2_rx_data_q <= 12'b0;
        end
        else begin
            ch1_rx_data_i <= {ch1_rx_data_i_h_d,ch1_rx_data_i_l};
            ch1_rx_data_q <= {ch1_rx_data_q_h_d,ch1_rx_data_q_l};
            ch2_rx_data_i <= {ch2_rx_data_i_h_d,ch2_rx_data_i_l};
            ch2_rx_data_q <= {ch2_rx_data_q_h_d,ch2_rx_data_q_l};
        end
    end
    
    reg             [11  : 0]           ch1_rx_data_i_d1                        ;
    reg             [11  : 0]           ch1_rx_data_i_d2                        ;
    reg             [11  : 0]           ch1_rx_data_q_d1                        ;
    reg             [11  : 0]           ch1_rx_data_q_d2                        ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_rx_data_i_d1 <= 12'b0;
            ch1_rx_data_i_d2 <= 12'b0;
            ch1_rx_data_q_d1 <= 12'b0;
            ch1_rx_data_q_d2 <= 12'b0;
        end
        else begin
            ch1_rx_data_i_d1 <= ch1_rx_data_i;
            ch1_rx_data_i_d2 <= ch1_rx_data_i_d1;
            ch1_rx_data_q_d1 <= ch1_rx_data_q;
            ch1_rx_data_q_d2 <= ch1_rx_data_q_d1;
        end
    end
    
    always @(posedge i_clk_smp) begin
        if(i_rst_smp) begin
            o_ch1_rx_data_i <= 12'b0;
            o_ch1_rx_data_q <= 12'b0;
            o_ch2_rx_data_i <= 12'b0;
            o_ch2_rx_data_q <= 12'b0;
        end
        else begin
            o_ch1_rx_data_i <= ch1_rx_data_i_d2;
            o_ch1_rx_data_q <= ch1_rx_data_q_d2;
            o_ch2_rx_data_i <= ch2_rx_data_i;
            o_ch2_rx_data_q <= ch2_rx_data_q;
        end
    end
    
/***********************************************************************************************************************
*
*                                          dac --> tx
*
***********************************************************************************************************************/
    
    OBUFDS #(
        .IOSTANDARD                     ( "LVDS"                                ),  // Specify the output I/O standard
        .SLEW                           ( "FAST"                                )   // Specify the output slew rate
    ) 
    OBUFDS_FB_CLK 
    (
        .O                              ( o_fb_clk_p                            ),  // Diff_p output (connect directly to top-level port)
        .OB                             ( o_fb_clk_n                            ),  // Diff_n output (connect directly to top-level port)
        .I                              ( i_clk_data                            )   // Buffer input
    );
    
    wire                                tx_frame                                ;
    
    assign tx_frame = i_clk_smp;

    OBUFDS #(
        .IOSTANDARD                     ( "LVDS"                                ),  // Specify the output I/O standard
        .SLEW                           ( "FAST"                                )   // Specify the output slew rate
    ) 
    OBUFDS_TX_FRAME 
    (
        .O                              ( o_tx_frame_p                          ),  // Diff_p output (connect directly to top-level port)
        .OB                             ( o_tx_frame_n                          ),  // Diff_n output (connect directly to top-level port)
        .I                              ( tx_frame                              )   // Buffer input 
    );
    
    reg                                 ch1_tx_data_flag                        ;
    reg                                 ch2_tx_data_flag                        ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            ch1_tx_data_flag <= 1'b0;
            ch2_tx_data_flag <= 1'b0;
        end
        else begin
            if(tx_frame) begin
                ch1_tx_data_flag <= ~ch1_tx_data_flag;
                ch2_tx_data_flag <= 1'b0;
            end
            else begin
                ch2_tx_data_flag <= ~ch2_tx_data_flag;
                ch1_tx_data_flag <= 1'b0;
            end
        end
    end
    
    reg             [5   : 0]           tx_data_h                               ;
    reg             [5   : 0]           tx_data_l                               ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            tx_data_h <= 6'b0;
            tx_data_l <= 6'b0;
        end
        else begin
            if(tx_frame) begin
                if(ch1_tx_data_flag) begin
                    tx_data_h <= i_ch1_tx_data_i[5:0];
                    tx_data_l <= i_ch1_tx_data_q[5:0];
                end
                else begin
                    tx_data_h <= i_ch1_tx_data_i[11:6];
                    tx_data_l <= i_ch1_tx_data_q[11:6];
                end
            end
            else begin
                if(ch2_tx_data_flag) begin
                    tx_data_h <= i_ch2_tx_data_i[5:0];
                    tx_data_l <= i_ch2_tx_data_q[5:0];
                end
                else begin
                    tx_data_h <= i_ch2_tx_data_i[11:6];
                    tx_data_l <= i_ch2_tx_data_q[11:6];
                end
            end
        end
    end
    
    reg             [5   : 0]           tx_data_h_d1                            ;
    reg             [5   : 0]           tx_data_h_d2                            ;
    reg             [5   : 0]           tx_data_l_d1                            ;
    reg             [5   : 0]           tx_data_l_d2                            ;
    
    always @(posedge i_clk_data) begin
        if(i_rst_data) begin
            tx_data_h_d1 <= 6'b0;
            tx_data_h_d2 <= 6'b0;
            tx_data_l_d1 <= 6'b0;
            tx_data_l_d2 <= 6'b0;
        end
        else begin
            tx_data_h_d1 <= tx_data_h;
            tx_data_h_d2 <= tx_data_h_d1;
            tx_data_l_d1 <= tx_data_l;
            tx_data_l_d2 <= tx_data_l_d1;
        end
    end
    
    wire            [5   : 0]           tx_data                                 ;
    
    generate
        for(i=0;i<=5;i=i+1) begin
            ODDR #(
                .DDR_CLK_EDGE           ( "SAME_EDGE"                           ), // "OPPOSITE_EDGE" or "SAME_EDGE" 
                .INIT                   ( 1'b0                                  ), // Initial value of Q: 1'b0 or 1'b1
                .SRTYPE                 ( "SYNC"                                )  // Set/Reset type: "SYNC" or "ASYNC" 
            )
            ODDR_HL
            (
                .Q                      ( tx_data[i]                            ), // 1-bit DDR output
                .C                      ( i_clk_data                            ), // 1-bit clock input
                .CE                     ( 1'b1                                  ), // 1-bit clock enable input
                .D1                     ( tx_data_h_d2[i]                       ), // 1-bit data input (positive edge)
                .D2                     ( tx_data_l_d2[i]                       ), // 1-bit data input (negative edge)
                .R                      ( i_rst_data                            ), // 1-bit reset
                .S                      ( 1'b0                                  )  // 1-bit set
            );
        end
    endgenerate

    generate
        for(i=0;i<=5;i=i+1) begin
            OBUFDS #(
                .IOSTANDARD                     ( "LVDS"                                ),  // Specify the output I/O standard
                .SLEW                           ( "FAST"                                )   // Specify the output slew rate
            )
            OBUFDS_TX_DATA 
            (
                .O                              ( o_tx_dout_p[i]                        ),  // Diff_p output (connect directly to top-level port)
                .OB                             ( o_tx_dout_n[i]                        ),  // Diff_n output (connect directly to top-level port)
                .I                              ( tx_data[i]                            )   // Buffer input 
            );
        end
    endgenerate
    
endmodule

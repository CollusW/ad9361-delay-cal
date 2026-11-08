`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/07/17 20:28:34
// Design Name: 
// Module Name: AD9361TxTypeCtrl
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


module AD9361TxTypeCtrl
    (
        input                                     i_clk                         ,
        input                                     i_rst                         ,
        
        input                 [7   : 0]           i_tx_type                     ,
        
        input                 [31  : 0]           i_tone_fcw                    ,
        
        input                 [11  : 0]           i_dac_i                       ,
        input                 [11  : 0]           i_dac_q                       ,
        
        output      reg       [11  : 0]           o_dac_i                       ,
        output      reg       [11  : 0]           o_dac_q
    );

/***********************************************************************************************************************
*
*                                       tone generate
*
***********************************************************************************************************************/
    
    reg             [7   : 0]           tx_type                                 ;

    always @(posedge i_clk) begin
        if(i_rst) begin
            tx_type <= 8'd0;
        end
        else begin
            tx_type <= i_tx_type;
        end
    end

    reg             [31  : 0]           tone_fcw                                ;

    always @(posedge i_clk) begin
        if(i_rst) begin
            tone_fcw <= 32'b0;
        end
        else begin
            tone_fcw <= i_tone_fcw;
        end
    end

/***********************************************************************************************************************
*
*                                       tone generate
*
***********************************************************************************************************************/

    reg             [31  : 0]           sum_fcw                                 ;
    reg                                 sum_fcw_sign                            ;

    always @(posedge i_clk) begin
        if(i_rst) begin
            sum_fcw      <= 32'b0;
            sum_fcw_sign <= 1'b0;
        end
        else begin
            if(tone_fcw[31]) begin
                sum_fcw      <= ~tone_fcw[31:0]+1'b1;
                sum_fcw_sign <= 1'b1;
            end
            else begin
                sum_fcw      <= tone_fcw[31:0];
                sum_fcw_sign <= 1'b0;
            end
        end
    end

    reg             [30  : 0]           reg_sum_fcw                             ;

    always @(posedge i_clk) begin
        if(i_rst) begin
            reg_sum_fcw <= 31'b0;
        end
        else begin
            reg_sum_fcw <= reg_sum_fcw + sum_fcw[30:0];
        end
    end
    
    wire            [15  : 0]           tone_phase                              ;
    
    assign tone_phase = reg_sum_fcw[30:15];
    
    wire            [31  : 0]           tone                                    ;

    DDS DDS
    (
        .aclk                           ( i_clk                                 ),
        .aresetn                        ( ~i_rst                                ),
        
        .s_axis_phase_tvalid            ( 1'b1                                  ),
        .s_axis_phase_tdata             ( tone_phase                            ),
        
        .m_axis_data_tvalid             (                                       ),
        .m_axis_data_tdata              ( tone                                  )
    );
    
    wire            [11  : 0]           tone_cos                                ;
    wire            [11  : 0]           tone_sin                                ;
    
    assign tone_cos = {tone[15],tone[15:5]};
    assign tone_sin = sum_fcw_sign ? ({~tone[31],~tone[31:21]} + 1'b1) : {tone[31],tone[31:21]};
	

/***********************************************************************************************************************
*
*                                      gen bpsk
*
***********************************************************************************************************************/
wire [11:0]         i_qpsk;
wire [11:0]         q_qpsk;
	
bpsk_qpsk bpsk_qpsk_inst
    (
        .i_clk                        (   i_clk     ) ,
        .i_rst                        (   i_rst     ) ,
										   	     
        .o_dac_i                      (   i_qpsk    ) ,
        .o_dac_q                      (   q_qpsk    )
    );                                           

/***********************************************************************************************************************
*
*                                       gen tx prbs (tx_type = 4, 2026-11-06 新增)
*
***********************************************************************************************************************/
wire [11:0]         i_tx_prbs;
wire [11:0]         q_tx_prbs;
	
ad9361_tx_prbs_gen ad9361_tx_prbs_gen_inst
    (
        .i_clk                        (   i_clk     ) ,
        .i_rst                        (   i_rst     ) ,
										   	     
        .o_dac_i                      (   i_tx_prbs ) ,
        .o_dac_q                      (   q_tx_prbs )
    );                                           

/***********************************************************************************************************************
*
*                                       output
*
***********************************************************************************************************************/
    //0：正常信号源1：单音信号源 2：qpsk信号源
    always @(posedge i_clk) begin
        if(i_rst) begin
            o_dac_i <= 12'b0;
            o_dac_q <= 12'b0;
        end
        else begin
            case(tx_type)
            	  
            	// I/Q
            	  
                8'd0 : begin
                    o_dac_i <= i_dac_i;
                    o_dac_q <= i_dac_q;
                end
                
                // TONE
                
                8'd1 : begin
                    o_dac_i <= tone_cos;
                    o_dac_q <= tone_sin;
                end

                // qpsk
                
                8'd2 : begin
                    o_dac_i <= i_qpsk;
                    o_dac_q <= q_qpsk;
                end
				
                // LO
                8'd3 : begin
                    o_dac_i <= 12'h7FF;
                    o_dac_q <= 12'h0;
                end

                // PRBS (TX delay 扫描专用, 2026-11-06 新增)
                // 度-17 码型与 ad9361_prbs_chk 配对, 配合 9361 内部数字回环 (0x3F5 D0=1)

                8'd4 : begin
                    o_dac_i <= i_tx_prbs;
                    o_dac_q <= q_tx_prbs;
                end

                default : begin
                    o_dac_i <= i_dac_i;
                    o_dac_q <= i_dac_q;
                end
                
            endcase
        end
    end
    
endmodule

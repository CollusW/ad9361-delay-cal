`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2023/07/06 15:47:06
// Design Name: 
// Module Name: ClockGen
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


module ClockGen
    (
        input                                     i_clk_osc                     ,    // osc clk 40MHz
        
        output                                    o_clk_cfg                     ,    // config clk 40MHz
        output                                    o_clk_100m                     ,    // config clk 40MHz
        output      reg                           o_rst_cfg                     ,
        
        input                                     i_x_clk_data_p                ,    // x ad9361 data clk 160MHz
        input                                     i_x_clk_data_n                ,
        
        output                                    o_adpdclk_LCK                   ,    // x sample clk 40MHz
        output                                    o_x_clk_smp                   ,    // x sample clk 40MHz
        output      reg                           o_x_rst_smp                   ,
        
        output                                    o_x_clk_sys                   ,    // x system clk 160MHz
        output      reg                           o_x_rst_sys                   ,
        output                                    o_x_clk_100M                   ,    // x system clk 160MHz
        output      reg                           o_x_rst_100M                   		
    );
    
/***********************************************************************************************************************
*
*                                        OSC Clock
*
***********************************************************************************************************************/
    
    wire                                locked_osc                              ;
    reg[15:0]                            asyn_rst;
    ClockGenOSC ClockGenOSC
    (
        .clk_in1                        ( i_clk_osc                             ),
        .clk_out1                       ( o_clk_cfg                             ),
        .clk_out2                       ( o_clk_100m                             ),
        .locked                         ( locked_osc                            )
    );
    
    always @(posedge o_clk_cfg,negedge locked_osc) begin
	    if(~locked_osc)
		    asyn_rst  <= 0;
	    else if(&asyn_rst)
		    asyn_rst <= asyn_rst;
	    else 
		    asyn_rst  <= asyn_rst+1;
    end
    always @(posedge o_clk_cfg) begin
	   if(asyn_rst>16'h1fff)
	       o_rst_cfg  <= 1'b0;
	   else 
	       o_rst_cfg <= 1'b1;
  //      o_rst_cfg <= ~locked_osc;
    end
/***********************************************************************************************************************
*
*                                    X-BAND AD9361 Clock
*
***********************************************************************************************************************/
    
    wire                                locked_x                                ;
    
    ClockGenX ClockGenX
    (
        .clk_in1_p                      ( i_x_clk_data_p                        ),
        .clk_in1_n                      ( i_x_clk_data_n                        ),
        .clk_out1                       ( o_x_clk_smp                           ),
        .clk_out2                       ( o_x_clk_sys                           ),
        .clk_out3                       ( o_x_clk_100M                          ),		
        .locked                         ( locked_x                              )
    );
    assign  o_adpdclk_LCK   =  locked_x;
    always @(posedge o_x_clk_smp) begin
        o_x_rst_smp <= ~locked_x;
    end

    always @(posedge o_x_clk_sys) begin
        o_x_rst_sys <= ~locked_x;
    end
    always @(posedge o_x_clk_100M) begin
        o_x_rst_100M <= ~locked_x;
    end
endmodule

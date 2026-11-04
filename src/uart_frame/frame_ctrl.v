`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2020/10/26 15:26:05
// Design Name: 
// Module Name: frame_ctrl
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


module frame_ctrl(
	input 	wire				i_clk_125M				,	
	input 	wire				i_clk_10M				,	
	input	wire				i_rst					,
	
	//input   wire[7:0]           i_DANID                 ,
    //rx 422 data 
	input	wire				i_req_valid				,	//
	input	wire	[7:0]		i_req_data				,	//
	//tx pass data to AD
	input   wire                i_slot_tx_rdy           ,   //接收m的数据后延时100us开始发送综控报文，否则发送心跳报文
    output  wire                o_ywdata_valid          ,
	output  wire   [7:0]        o_ywdata                ,
    output 	wire 		        o_pass_start     		,	//透传包读取开始
    output 	wire 		        o_pass_end       		,	//透传包读取结束
	//rx 422 parameter 
    output  wire   [7:0]         o_frm_dat1              ,
    output  wire   [7:0]         o_frm_dat2              ,
    output  wire   [7:0]         o_frm_dat3              ,
    output  wire   [7:0]         o_frm_dat4              ,
    output  wire   [7:0]         o_frm_dat5              ,
    output  wire   [7:0]         o_frm_dat6              ,
    output  wire   [7:0]         o_frm_dat7              ,
    output  wire   [7:0]         o_frm_dat8              ,
    output  wire   [7:0]         o_frm_dat9              ,
	output  wire   [7:0]         o_cmd_type              ,
    output	wire				 o_frame_done			 ,	//一帧正确接收完成
    output 	wire 		         o_frame_error			 ,	//当前帧校验不通过	
		
	//////////////////////////////////////////////////////
    //rx  AD data to 422
	input	wire				 i_ad_valid				 ,	//
	input	wire	[7:0]		 i_ad_data				 ,	//
	output	wire				 o_resp_done			,
    //rx  fpga parameter 					 
	input   wire   [7:0]         i_resp_frm_len         ,  //除帧头和帧尾的长度
    input   wire   [7:0]         i_resp_frm_dat1        ,
    input   wire   [7:0]         i_resp_frm_dat2        ,
    input   wire   [7:0]         i_resp_frm_dat3        ,
    input   wire   [7:0]         i_resp_frm_dat4        ,
    input   wire   [7:0]         i_resp_frm_dat5        ,
    input   wire   [7:0]         i_resp_frm_dat6        ,
    input   wire   [7:0]         i_resp_frm_dat7        ,
    input   wire   [7:0]         i_resp_frm_dat8        ,
    input   wire   [7:0]         i_resp_frm_dat9        ,
	input   wire   [7:0]         i_resp_cmd_type        ,
    input	wire				 i_resp_frame_en   	    ,	//一帧正确接收完成	
    //tx to 422 

	output	wire				 o_resp_valid			,
	output	wire   [7:0]		 o_resp_data			,
    input          [31:0]	     time_cnt

    );
		
wire                             s_frm_dat1;
wire                             s_frm_dat2;
wire                             s_frm_dat3;
wire                             s_frm_dat4;
wire                             s_frm_dat5;
wire                             s_frm_dat6;
wire                             s_frm_dat7;
wire                             s_frm_dat8;
wire                             s_frm_dat9;
					              


wire		                     slot_tx_rdy	    ;   //
wire		                     passdata_rdy	    ;   //

wire                             syw_valid          ;
wire   [7:0]                     syw                ;
wire 		                     syw_start          ;	//透传包读取开始
wire 		                     syw_end            ;	//透传包读取结束	 
/***********************************************************************************************************************
*
*                                    串口数据解析
*
***********************************************************************************************************************/
frame_req frame_req_inst(
	.i_clk_125M				    (i_clk_125M		  ),	
	.i_clk_10M				    (i_clk_10M		  ),	
	.i_rst					    (i_rst			  ),
		
   // .i_DANID                    (i_DANID          ),		
    .i_req_valid				(i_req_valid	  ),	
    .i_req_data					(i_req_data		  ),	
												  
	// .i_slot_tx_rdy              (o_pass_tx_rdy    ),	//读综控使能标志，数据从i_ywdata_valid出来										  
	// .o_passdata_rdy             (passdata_rdy     ),	//当前有综控数据										  
    .o_ywdata_valid             (syw_valid        ),                              //input   wire                
	.o_ywdata                   (syw              ),                              //output  wire                
    .o_pass_start     		    (syw_start        ),	//透传包读取开始           //output 	reg 		        
    .o_pass_end       		    (syw_end          ),	//透传包读取结束           //output 	reg 	
											      
    .o_frm_dat1                 (o_frm_dat1       ),
    .o_frm_dat2                 (o_frm_dat2       ),
    .o_frm_dat3                 (o_frm_dat3       ),
    .o_frm_dat4                 (o_frm_dat4       ),
    .o_frm_dat5                 (o_frm_dat5       ),
    .o_frm_dat6                 (o_frm_dat6       ),
    .o_frm_dat7                 (o_frm_dat7       ),
    .o_frm_dat8                 (o_frm_dat8       ),
    .o_frm_dat9                 (o_frm_dat9       ),
    .o_cmd_type                 (o_cmd_type       ),
    .o_frame_done			    (o_frame_done     ),	//一帧正确接收完成
    .o_frame_error			    (o_frame_error    )	//当前帧校验不通过
												  
    );	 
	
(*mark_debug="true"*)reg     i_per_rst;

	always@(posedge i_clk_125M)
     if(i_rst)begin 
		  i_per_rst      <= 1'b0;
     end else if(o_frame_done & (o_cmd_type == 8'he6)) begin 
	      if(o_frm_dat1 == 8'd1)
		      i_per_rst      <= 1'b1;
		  else if(o_frm_dat1 == 8'd0)
		      i_per_rst      <= 1'b0;
		  else 
		      i_per_rst   <= i_per_rst;
     end else 
	      i_per_rst   <= i_per_rst;
	
	
/***********************************************************************************************************************
*
*                                    DZ回复为串口数据还是默认数据
*
***********************************************************************************************************************/	 
//判断综控passdata_rdy是否有可读包，然后在时隙读启动i_slot_tx_rdy之后产生读综控使能标志，数据从i_ywdata_valid出来
heart_frame heart_frame_inst(
	.i_clk      			    (i_clk_125M		  ),	
	.i_rst					    (i_rst			  ),
  //  .i_DANID			     	(i_DANID          ),	//			
																	 
    // .o_pass_tx_rdy              (o_pass_tx_rdy    ),   //读综控使能标志，数据从i_ywdata_valid出来
    .i_slot_tx_rdy              (i_slot_tx_rdy    ),   //时隙要开始读包
    // .i_passdata_rdy             (passdata_rdy     ),   //综控是否有可读包
    .i_ywdata_valid             (syw_valid        ),
    .i_ywdata                   (syw              ),
    .i_pass_start     		    (syw_start        ),	//透传包读取开始
    .i_pass_end       		    (syw_end          ),	//透传包读取结束
	
    .o_syw_valid                (o_ywdata_valid   ),
    .o_syw                      (o_ywdata         ),
    .o_syw_start      		    (o_pass_start     ),	//透传包读取开始
    .o_syw_end     		        (o_pass_end       ),    //透传包读取结束	
	.time_cnt                   (time_cnt         )
    );
/***********************************************************************************************************************
*
*                                    串口回复组帧
*
***********************************************************************************************************************/		
frame_resp frame_resp_inst(
	.i_clk_125M				    (i_clk_125M		  ),	
	.i_clk_10M				    (i_clk_10M		  ),	
	.i_rst					    (i_rst			  ),
	
	.i_per_rst                  (i_per_rst        ),
    // .i_DANID                    (i_DANID          ),	
    .i_req_valid				(i_ad_valid  	  ),	
    .i_req_data					(i_ad_data		  ),	
	.o_frame_done               (o_resp_done      ),
    //rx  fpga parameter 					 
	.i_frm_len                  (i_resp_frm_len   ),  //除帧头和帧尾的长度
    .i_frm_dat1                 (i_resp_frm_dat1  ),
    .i_frm_dat2                 (i_resp_frm_dat2  ),
    .i_frm_dat3                 (i_resp_frm_dat3  ),
    .i_frm_dat4                 (i_resp_frm_dat4  ),
    .i_frm_dat5                 (i_resp_frm_dat5  ),
    .i_frm_dat6                 (i_resp_frm_dat6  ),
    .i_frm_dat7                 (i_resp_frm_dat7  ),
    .i_frm_dat8                 (i_resp_frm_dat8  ),
    .i_frm_dat9                 (i_resp_frm_dat9  ),
	.i_cmd_type                 (i_resp_cmd_type  ),
    .i_frame_en   		        (i_resp_frame_en  ),	//一帧正确接收完成
	//tx to rs422
	.o_data_en                  (o_resp_valid     ),
	.o_data                     (o_resp_data      )

    );
	


   
endmodule

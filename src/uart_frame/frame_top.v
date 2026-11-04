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


module frame_top(
	input 	wire				i_clk				    ,	
	input	wire				i_rst					,
	///////rx tx 422
	output                      o_uart_tx               ,     //D7
    input                       i_uart_rx               ,     //E7	
	//tx pass data to AD
	input   wire                i_slot_tx_rdy           , 
    output  wire                o_ywdata_valid          ,
	output  wire   [7:0]        o_ywdata                ,
    output 	wire 		        o_pass_start     		,	//透传包读取开始
    output 	wire 		        o_pass_end       		,	//透传包读取结束
	
	//ouput parameter control 
	output wire                  o_zj_en                 ,//自检请求包使能
	output wire    [31:0]        o_DANID                 ,//输出DAN的ID地址码
	output wire                  o_DANID_en              ,//输出DAN的ID地址码使能

	output wire    [15:0]        o_FTW                   ,//输出频点号
	output wire                  o_FTW_en                ,
	output wire    [7:0]         o_TR_SEL                ,//天线控制
	output wire                  o_TR_SEL_en             ,
	output wire    [7:0]         o_Mode                  ,//工作模式选择
	output wire                  o_Mode_en               ,	
	//AGC和MAGC情况下的区别
    output wire    [7:0]         o_SRC                   ,//0：正常信号源1：单音信号源 2：qpsk信号源
    output wire                  o_SRC_en                ,	
	output wire    [7:0]         o_AGC                   ,//AD9361的AGC控制
	output wire                  o_AGC_en                ,	
	output wire    [7:0]         o_ATT                   ,//AD9361输出的信号衰减
	output wire                  o_ATT_en                ,
	output wire    [7:0]         o_uart_loop             ,//422串口回环测试
	output wire                  o_uart_loop_en          ,		
	output wire    [7:0]         o_rsv                   ,//预留参数查询命令
	output wire                  o_rsv_en                ,		

	//////////////////////////////////////////////////////
    //rx  AD data to 422
	input	wire				 i_ad_valid				,	
	input	wire	[7:0]		 i_ad_data				,	
	output  wire                 o_resp_done            ,
    //rx  fpga parameter 					 
    ///////////////////////////////////////////////////	
	//input parater to pc	
	//ouput parameter control 
	input    wire  [31:0]        i_DANID_resp           ,
	input    wire  [15:0]        i_ftw_resp             ,
	input    wire  [7 :0]        i_TR_SEL_resp          ,
	input    wire  [7 :0]        i_mode_resp            ,
	input    wire  [7 :0]        i_agc_resp             ,
	input    wire  [7 :0]        i_adsrc_resp           ,
	input    wire  [7 :0]        i_att_resp             ,
	input    wire  [7 :0]        i_loop_resp            ,
	input    wire  [15 :0]       i_rsv_resp             ,
													    
	input    wire                i_zj_en                ,  //zj回复使能
	input    wire                i_RF_LCK               ,  //射频板时钟锁定状态
	input    wire                i_adrx_LCK             ,  //ad发送本振时钟锁定状态
	input    wire                i_adtx_LCK             ,  //ad接收本振射频板时钟锁定状态
	input    wire                i_adpdclk_LCK          ,   //ad接随路时钟锁定状态
    //tx to 422 
	// output	wire				 o_resp_valid			,
	// output	wire   [7:0]		 o_resp_data			,
  
    input   wire   [31:0]        time_cnt                   //时间戳
   // input   wire                 i_slot_txen                //主设备发送帧使能  
    );
///////////////////////////////////////////////////////////////////////////////
//////uart protocol
///////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////////////// 	 	
	//rx 422 parameter 
    wire   [7:0]        rs422_frm_dat1              ;
    wire   [7:0]        rs422_frm_dat2              ;
    wire   [7:0]        rs422_frm_dat3              ;
    wire   [7:0]        rs422_frm_dat4              ;
    wire   [7:0]        rs422_frm_dat5              ;
    wire   [7:0]        rs422_frm_dat6              ;
    wire   [7:0]        rs422_frm_dat7              ;
    wire   [7:0]        rs422_frm_dat8              ;
    wire   [7:0]        rs422_frm_dat9              ;
	wire   [7:0]        rs422_cmd_type              ;
    wire				rs422_frame_done  			;//一帧正确接收完成
    wire 		        rs422_frame_error 			;//当前帧校验不通过	
	
    wire   [7:0]        par_resp_frm_len  	         ;
    wire   [7:0]        par_resp_frm_dat1 	         ;
    wire   [7:0]        par_resp_frm_dat2 	         ;
    wire   [7:0]        par_resp_frm_dat3 	         ;
    wire   [7:0]        par_resp_frm_dat4 	         ;
    wire   [7:0]        par_resp_frm_dat5 	         ;
    wire   [7:0]        par_resp_frm_dat6 	         ;
    wire   [7:0]        par_resp_frm_dat7 	         ;
    wire   [7:0]        par_resp_frm_dat8 	         ;
    wire   [7:0]        par_resp_frm_dat9 	         ;
    wire   [7:0]        par_resp_cmd_type 	         ;
    wire                par_resp_frame_en 	         ;
		
(*mark_debug="true"*)   wire                    user_wr_valid     ;
(*mark_debug="true"*)	wire[7:0]               user_wr_data      ;
(*mark_debug="true"*)	wire[7:0]               user_rd_data              ;
(*mark_debug="true"*)	wire                    user_rd_en                ;

frame_ctrl frame_ctrl_inst(
    .i_clk_125M						(  i_clk					),	
    .i_clk_10M						(  i_clk			     	),	
    .i_rst							(  i_rst			    	),
	
	
   // .i_DANID                        (  o_DANID[31:24]           ),	
    //rx 422 data                      
    .i_req_valid					(  user_rd_en   		    ),	//RS422 rx data enable 
    .i_req_data						(  user_rd_data 	        ),	//RS422 rx data
	//tx pass data to AD               
	//tx pass data 
    .i_slot_tx_rdy                  (  i_slot_tx_rdy            ),	
    .o_ywdata_valid                 (  o_ywdata_valid           ),
	.o_ywdata                       (  o_ywdata                 ),
    .o_pass_start     		        (  o_pass_start             ),	//透传包读取开始
    .o_pass_end       		        (  o_pass_end               ),	//透传包读取结束
	//rx 422 parameter                 
    .o_frm_dat1                     (  rs422_frm_dat1         ),
    .o_frm_dat2                     (  rs422_frm_dat2         ),
    .o_frm_dat3                     (  rs422_frm_dat3         ),
    .o_frm_dat4                     (  rs422_frm_dat4         ),
    .o_frm_dat5                     (  rs422_frm_dat5         ),
    .o_frm_dat6                     (  rs422_frm_dat6         ),
    .o_frm_dat7                     (  rs422_frm_dat7         ),
    .o_frm_dat8                     (  rs422_frm_dat8         ),
    .o_frm_dat9                     (  rs422_frm_dat9         ),
	.o_cmd_type                     (  rs422_cmd_type         ),
    .o_frame_done			        (  rs422_frame_done       ),	//一帧正确接收完成
    .o_frame_error			        (  rs422_frame_error      ),	//当前帧校验不通过	
		
	//////////////////////////////////////////////////////
    //rx  AD data to 422
	.i_ad_valid				        (   i_ad_valid	          ),	//
	.i_ad_data				        (   i_ad_data	          ),	//
	.o_resp_done			        (   o_resp_done	          ),															    
    //rx  fpga parameter 			  	 	                    
	.i_resp_frm_len                 (   par_resp_frm_len      ),  //除帧头和帧尾的长度
    .i_resp_frm_dat1                (   par_resp_frm_dat1     ),
    .i_resp_frm_dat2                (   par_resp_frm_dat2     ),
    .i_resp_frm_dat3                (   par_resp_frm_dat3     ),
    .i_resp_frm_dat4                (   par_resp_frm_dat4     ),
    .i_resp_frm_dat5                (   par_resp_frm_dat5     ),
    .i_resp_frm_dat6                (   par_resp_frm_dat6     ),
    .i_resp_frm_dat7                (   par_resp_frm_dat7     ),
    .i_resp_frm_dat8                (   par_resp_frm_dat8     ),
    .i_resp_frm_dat9                (   par_resp_frm_dat9     ),
	.i_resp_cmd_type                (   par_resp_cmd_type     ),
    .i_resp_frame_en   	            (   par_resp_frame_en     ),	//一帧正确接收完成	
    //tx to 422                                               

	.o_resp_valid			        (   user_wr_valid	      ),
	.o_resp_data			        (   user_wr_data	      ),
    .time_cnt                       (   time_cnt              )	

    );
reg  rev_ok;
reg  o_resp_done_r     ;
reg  rs422_frame_done_r;
always@(posedge i_clk)begin 
	o_resp_done_r      <= o_resp_done      ;
	rs422_frame_done_r <= rs422_frame_done ;
end  	
   
always@(posedge i_clk)begin 
    if(i_rst)begin 
	    rev_ok       <= 1'b0;    
	end else if(~rs422_frame_done_r&&rs422_frame_done)begin
	    rev_ok       <= 1'b1;    
	end else if(~o_resp_done_r&&o_resp_done)begin
        rev_ok       <= 1'b0;      
	end else begin 
	    rev_ok       <= rev_ok;      
	end 
end  	
/***********************************************************************************************************************
*
*                                    解析数据和组回复数据
*
***********************************************************************************************************************/
frame_par_m frame_par_m_inst(
	.i_clk    				        (  i_clk			     	),	
	.i_rst					        (  i_rst			    	),
	
	//pc to fpga 
    .i_frm_dat1                     (  rs422_frm_dat1           ),
    .i_frm_dat2                     (  rs422_frm_dat2           ),
    .i_frm_dat3                     (  rs422_frm_dat3           ),
    .i_frm_dat4                     (  rs422_frm_dat4           ),
    .i_frm_dat5                     (  rs422_frm_dat5           ),
    .i_frm_dat6                     (  rs422_frm_dat6           ),
    .i_frm_dat7                     (  rs422_frm_dat7           ),
    .i_frm_dat8                     (  rs422_frm_dat8           ),
    .i_frm_dat9                     (  rs422_frm_dat9           ),
	.i_cmd_type                     (  rs422_cmd_type           ),
    .i_frame_done			        (  rs422_frame_done         ),	
	.rev_ok                         (  rev_ok                   ),	
	
	//ouput parameter control 
	.o_zj_en                        (  o_zj_en                  ), 
	.o_DANID                        (  o_DANID                  ),//输出DAN的ID地址码
	.o_DANID_en                     (  o_DANID_en               ),//输出DAN的ID地址码使能
	.o_FTW                          (  o_FTW                    ),//输出频点号
	.o_FTW_en                       (  o_FTW_en                 ),
	.o_TR_SEL                       (  o_TR_SEL                 ),//天线控制
	.o_TR_SEL_en                    (  o_TR_SEL_en              ),
	.o_Mode                         (  o_Mode                   ),//工作模式选择
	.o_Mode_en                      (  o_Mode_en                ),	
	//AGC和MAGC情况下的区别
    .o_SRC   	                    (  o_SRC                    ),
    .o_SRC_en	                    (  o_SRC_en                 ),
	.o_AGC                          (  o_AGC                    ),//AD9361的AGC控制
	.o_AGC_en                       (  o_AGC_en                 ),	
	.o_ATT                          (  o_ATT                    ),//AD9361输出的信号衰减
	.o_ATT_en                       (  o_ATT_en                 ),
	.o_uart_loop                    (  o_uart_loop              ),//422串口回环测试
	.o_uart_loop_en                 (  o_uart_loop_en           ),		
	.o_rsv                          (  o_rsv                    ),//预留参数查询命令
	.o_rsv_en                       (  o_rsv_en                 ),		
												       														
	//////////////////////////////////////////////////////
    //fpga to pc 					 
	.o_resp_frm_len                 (  par_resp_frm_len         ),  
    .o_resp_frm_dat1                (  par_resp_frm_dat1        ),
    .o_resp_frm_dat2                (  par_resp_frm_dat2        ),
    .o_resp_frm_dat3                (  par_resp_frm_dat3        ),
    .o_resp_frm_dat4                (  par_resp_frm_dat4        ),
    .o_resp_frm_dat5                (  par_resp_frm_dat5        ),
    .o_resp_frm_dat6                (  par_resp_frm_dat6        ),
    .o_resp_frm_dat7                (  par_resp_frm_dat7        ),
    .o_resp_frm_dat8                (  par_resp_frm_dat8        ),
    .o_resp_frm_dat9                (  par_resp_frm_dat9        ),
	.o_resp_cmd_type                (  par_resp_cmd_type        ),
    .o_resp_frame_en   	            (  par_resp_frame_en        ),		
    ///////////////////////////////////////////////////	
	//input parater to pc	
	//ouput parameter control 
	.i_DANID_resp                   (  i_DANID_resp             ),
	.i_ftw_resp                     (  i_ftw_resp               ),
	.i_TR_SEL_resp                  (  i_TR_SEL_resp            ),
	.i_mode_resp                    (  i_mode_resp              ),
	.i_agc_resp                     (  i_agc_resp               ),
	.i_adsrc_resp                   (  i_adsrc_resp             ),
	.i_att_resp                     (  i_att_resp               ),
	.i_loop_resp                    (  i_loop_resp              ),
	.i_rsv_resp                     (  i_rsv_resp               ),
										 					   
	 .i_zj_en                       (  i_zj_en                  ),  //zj回复使能
	 .i_RF_LCK                      (  i_RF_LCK                 ),  //射频板时钟锁定状态
	 .i_adrx_LCK                    (  i_adrx_LCK               ),  //ad发送本振时钟锁定状态
	 .i_adtx_LCK                    (  i_adtx_LCK               ),  //ad接收本振射频板时钟锁定状态
	 .i_adpdclk_LCK                 (  i_adpdclk_LCK            )   //ad接随路时钟锁定状态
    );

/***********************************************************************************************************************
*
*                                    串口模块
*
***********************************************************************************************************************/

(*mark_debug="true"*)	wire	[10:0]			user_rd_count	  ;	                     //串口读取缓存空间中缓存的数据
(*mark_debug="true"*)	wire	     			user_rd_empty	  ;	                     //串口读取缓存空间中缓存的数据
(*mark_debug="true"*)   wire					cfg_valid       =  1'b1	    ;	         //串口配置信息有效信号
  	//wire	[31:0]						        cfg_baud_rate	=  'd109    ;            //串口波特率        //921600
   	wire	[31:0]						        cfg_baud_rate	=  'd72    ;            //串口波特率        //1382400
   	wire	[2:0]						        cfg_mode		=  3'b000   ;	         //串口模式配置      //无校验，1bit停止位
	reg                                         uart_rst;
uart_user           uart_inst
(
     .i_clk						   (   i_clk		         ),	// 大于波特率的10倍以
     .i_rst						   (   i_rst                 ),	// 同步复位，高有效
     							    	  
     .i_uart_rx					   (   i_uart_rx	         ),	// 连接外部
     .o_uart_tx					   (   o_uart_tx	    	 ),	// 连接外部	
     							       
     .i_user_wr_valid			   (   user_wr_valid	     ),	//通过串口发鿁的数据有效
     .i_user_wr_data			   (   user_wr_data	         ),	//通过串口发鿁的数据
     							      
     							      
     .o_user_rd_data			   (   user_rd_data		     ),  //读取的数捿
     .i_uart_rd_en				   (   user_rd_en	    	 ),  //
     .o_uart_rd_count			   (   user_rd_count		 ),	//读取缓存空间中缓存的数据釿
     .o_uart_rd_empty			   (   user_rd_empty		 ),	//读取缓存空间中缓存的数据釿
     							    	  			    
     .i_cfg_valid				   (   cfg_valid	     	 ),	//配置信息有效信号
     .i_cfg_baud_rate			   (   cfg_baud_rate		 ),  //串口波特玿
     .i_cfg_mode				   (   cfg_mode			     )   //串口模式配置
);	
   
 //非空即读
 assign    user_rd_en   =    ~user_rd_empty     ;
   
endmodule

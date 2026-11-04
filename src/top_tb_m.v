`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer:
//
// Create Date:   
// Design Name: 
// Module Name: 
// Project Name:  
// Target Device:  
// Tool versions:  
// Description: 
//
// Verilog Test Fixture created by ISE for module: 
//
// Dependencies:
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
////////////////////////////////////////////////////////////////////////////////
//`define     t_link 
`define     z_link 
module top_tb_m;
			   

	reg          i_clk_sys;
	reg          i_clk_samp;
	reg          i_rst;
	
    reg          i_srst;
    reg          i_Z_CLK ;
   	initial begin
		// Initialize Inputs
	   i_clk_sys       = 1'b0;
	   i_clk_samp      = 1'b0;
	   i_Z_CLK         = 1'b0;
	   i_rst = 1;
		// Wait 100 ns for global reset to finish
		#100;
		i_rst = 0;
		// Add stimulus here
	end
   	initial begin
	   i_srst = 1;
		// Wait 100 ns for global reset to finish
		#250
		i_srst = 1'b0;
		// Add stimulus here
	end
		
    parameter PERIOD = 4;  
	
    always begin
      i_clk_sys = 1'b0;
      #(PERIOD/2) i_clk_sys = 1'b1;
      #(PERIOD/2);
    end  

    always begin
      i_clk_samp = 1'b0;
      #(20/2) i_clk_samp = 1'b1;
      #(20/2);
    end  
	
    always begin
      i_Z_CLK = 1'b0;
      #(10/2) i_Z_CLK = 1'b1;
      #(10/2);
    end  
//********************************************************************************
//////////////////////////////////////////
parameter        reg_num_yw  =   65  ;             //业务数据测试
parameter        reg_num_par =   13;             //配置参数测试，格式基本一致，数据和类型不同

//
//下行业务
//wire[8*66-1:0]   pass_pro       ={8'hE4,8'h41,8'h3c,8'h00,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'h0a,8'h0b,8'h0c,8'h0d,8'h0e,8'h0f,8'h10,8'h11,8'h12,8'h13,8'h14,8'h15,8'h16,8'h17,8'h18,8'h19,8'h1a,8'h1b,8'h1c,8'h1d,8'h1e,8'h1f,8'h20,8'h21,8'h22,8'h23,8'h24,8'h25,8'h26,8'h27,8'h28,8'h29,8'h2a,8'h2b,8'h2c,8'h2d,8'h2e,8'h2f,8'h30,8'h31,8'h32,8'h33,8'h34,8'h35,8'h36,8'h37,8'h38,8'h39,8'h3a,8'h98,8'haa,8'haa,8'heb};
//上行业务
wire[8*66-1:0]   pass_pro       ={8'hE4,8'h42,8'h3c,8'h00,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'h0a,8'h0b,8'h0c,8'h0d,8'h0e,8'h0f,8'h10,8'h11,8'h12,8'h13,8'h14,8'h15,8'h16,8'h17,8'h18,8'h19,8'h1a,8'h1b,8'h1c,8'h1d,8'h1e,8'h1f,8'h20,8'h21,8'h22,8'h23,8'h24,8'h25,8'h26,8'h27,8'h28,8'h29,8'h2a,8'h2b,8'h2c,8'h2d,8'h2e,8'h2f,8'h30,8'h31,8'h32,8'h33,8'h34,8'h35,8'h36,8'h37,8'h38,8'h39,8'h3a,8'h1a,8'h1a,8'haa,8'heb};

//////////////////////////////////////////////////////
//wire[14*8-1:0]   inner_pro      ={8'hE4,8'hf0,8'h0a,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'haa,8'hec};    //自检消息定义
//wire[14*8-1:0]   inner_pro      ={8'hE4,8'hf2,8'h0a,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'hb2,8'hec};    //ID配置消息
//wire[14*8-1:0]   inner_pro      ={8'hE4,8'hf4,8'h0a,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'h32,8'hec};    //载波频点配置
//wire[14*8-1:0]   inner_pro      ={8'hE4,8'hf6,8'h0a,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'hb1,8'hec};    //天线选择配置
wire[14*8-1:0]   inner_pro      ={8'hE4,8'hf8,8'h0a,8'h01,8'h02,8'h03,8'h04,8'h05,8'h06,8'h07,8'h08,8'h09,8'h32,8'hec};    //工作模式配置

reg                                  i_req_valid ;
reg[7:0]                             i_req_data  ;           
reg[15:0]                            cnt         ;
reg[3:0]                             cnt_r       ;
//
reg[7:0]   pass_pro_1[65:0];
reg[7:0]   inner_pro_1[13:0];

//parameter      reg_num_1        =40;
//reg[7:0]       rxdata[(reg_num_1-1):0];
//genvar i;			
//generate for (i=0;i<reg_num_1;i=i+1) begin	:  a7resp_dat
//always@(posedge clk)    
//   if(!rstn)   
//   dataout[(i+1)*8-1:i*8] <= 0;
//   else 
//   dataout[(i+1)*8-1:i*8] <= rxdata[i];
//end
//endgenerate	


genvar i;
generate  for(i=0;i<=66;i=i+1) 
always@(posedge i_Z_CLK)
     if(i_rst)begin 
         pass_pro_1[i]   <= 8'd0;
	 end else 
	begin     	
	    pass_pro_1[i]    <= pass_pro[(66-i)*8-1:(65-i)*8];	
	end 
endgenerate


genvar j;
generate  for(j=0;j<=13;j=j+1) 
always@(posedge i_Z_CLK)
     if(i_rst)begin 
         inner_pro_1[j]   <= 8'd0;
	 end else 
	 begin     	
	     inner_pro_1[j]    <= inner_pro[(14-j)*8-1:(13-j)*8];	
	 end 
endgenerate

always@(posedge i_Z_CLK)
begin
    if(i_rst)begin 
		cnt    <= 16'd0;
	end else if(&cnt_r)
	begin
	    cnt    <= cnt + 1'b1;
		 
	end else 
	begin 	
	    cnt    <= cnt;	
	end 
end 

always@(posedge i_Z_CLK)
begin
    if(i_rst) 
		cnt_r    <= 4'd0;
	else 
		cnt_r    <= cnt_r + 1'b1;
end 

//always@(posedge i_Z_CLK)
//begin
//    if(i_rst)begin 
//        i_req_valid  <=1'b0;
//		i_req_data   <= 8'd0;
//	end else if(&cnt_r  &&  (cnt <= reg_num_par))
//	begin
//        i_req_valid  <=1'b1;
//		i_req_data   <= inner_pro_1[cnt];
//	end else 
//	begin 
//        i_req_valid  <=1'b0;
//	end 
//end 

always@(posedge i_Z_CLK)
begin
    if(i_rst)begin 
        i_req_valid  <=1'b0;
		i_req_data   <= 8'd0;
	end else if(&cnt_r  &&  (cnt <= reg_num_yw))
	begin
        i_req_valid  <=1'b1;
		i_req_data   <= pass_pro_1[cnt];
	end else 
	begin 
        i_req_valid  <=1'b0;
	end 
end 

//////////////////////////////////////////////
  wire [15:0] crc_out;
 wire  crc_out_valid;
crc crc_inst(
  .data_in     (i_req_data ),
  .crc_en      (i_req_valid),
  .crc_out     (crc_out    ),
  .crc_out_valid    (crc_out_valid),
  .rst         (i_rst      ),
  .clk         (i_Z_CLK    )
 );
//////////////////////////////////////////////

//////////////////////////////////////////
wire [7:0]                       s_frm_dat1;
wire [7:0]                       s_frm_dat2;
wire [7:0]                       s_frm_dat3;
wire [7:0]                       s_frm_dat4;
wire [7:0]                       s_frm_dat5;
wire [7:0]                       s_frm_dat6;
wire [7:0]                       s_frm_dat7;
wire [7:0]                       s_frm_dat8;
wire [7:0]                       s_frm_dat9;
wire [7:0]                       s_cmd_type;			              
wire				             o_frame_done	;	//一帧正确接收完成
wire		                     o_frame_error	;//当前帧校验不通过
wire                                  user_wr_valid ;
wire[7:0]                             user_wr_data  ;   
wire[7:0]                             o_ywdata  ;   
wire                o_passdata_rdy           ;	 
frame_req frame_req(
	.i_clk_125M				    (i_Z_CLK		),	
	.i_clk_10M				    (i_Z_CLK		),	
	.i_rst					    (i_rst			),

    .i_req_valid				(i_req_valid	),	//
    .i_req_data			        (i_req_data		),	//
	
  // .i_req_valid				(user_wr_valid	),	//
  //.i_req_data					(user_wr_data		),	//
	
	.i_slot_tx_rdy              (o_pass_tx_rdy       ),
    .o_passdata_rdy             (o_passdata_rdy   ),
    .o_ywdata_valid             (o_ywdata_valid ) ,                              //input   wire                
	.o_ywdata                   (o_ywdata       ) ,                              //output  wire                
    .o_pass_start     		    (o_pass_start   ),	//透传包读取开始           //output 	reg 		        
    .o_pass_end       		    (o_pass_end     ),	//透传包读取结束           //output 	reg 	


//	.i_slot_tx_rdy              (1'b1           ),
//    .o_ywdata_valid             (o_ywdata_valid ) ,                              //input   wire                
//	.o_ywdata                   (o_ywdata       ) ,                              //output  wire                
//    .o_pass_start     		    (o_pass_start   ),	//透传包读取开始           //output 	reg 		        
//    .o_pass_end       		    (o_pass_end     ),	//透传包读取结束           //output 	reg 		

	
											    
    .o_frm_dat1                 (s_frm_dat1     ),
    .o_frm_dat2                 (s_frm_dat2     ),
    .o_frm_dat3                 (s_frm_dat3     ),
    .o_frm_dat4                 (s_frm_dat4     ),
    .o_frm_dat5                 (s_frm_dat5     ),
    .o_frm_dat6                 (s_frm_dat6     ),
    .o_frm_dat7                 (s_frm_dat7     ),
    .o_frm_dat8                 (s_frm_dat8     ),
    .o_frm_dat9                 (s_frm_dat9     ),
	.o_cmd_type                 (s_cmd_type     ),
    .o_frame_done			    (o_frame_done   ),	//一帧正确接收完成
    .o_frame_error			    (o_frame_error  )	//当前帧校验不通过

    );	
	
	
frame_par_m frame_par_m_inst(
	.i_clk    				        (  i_Z_CLK			     	),	
	.i_rst					        (  i_rst			    	),
	
	//pc to fpga 
    .i_frm_dat1                     (  s_frm_dat1              ),
    .i_frm_dat2                     (  s_frm_dat2              ),
    .i_frm_dat3                     (  s_frm_dat3              ),
    .i_frm_dat4                     (  s_frm_dat4              ),
    .i_frm_dat5                     (  s_frm_dat5              ),
    .i_frm_dat6                     (  s_frm_dat6              ),
    .i_frm_dat7                     (  s_frm_dat7              ),
    .i_frm_dat8                     (  s_frm_dat8              ),
    .i_frm_dat9                     (  s_frm_dat9              ),
	.i_cmd_type                     (  s_cmd_type              ),
    .i_frame_done			        (  o_frame_done            ),	
	
								
    ///////////////////////////////////////////////////	
	//input parater to pc	
	//ouput parameter control 
	.i_DANID_resp                   ( s_frm_dat1           ),
	.i_ftw_resp                     ( s_frm_dat1           ),
	.i_TR_SEL_resp                  ( s_frm_dat1           ),
	.i_mode_resp                    ( s_frm_dat1           ),
	.i_agc_resp                     ( s_frm_dat1           ),
	.i_adsrc_resp                   ( s_frm_dat1           ),
	.i_att_resp                     ( s_frm_dat1           ),
	.i_loop_resp                    ( s_frm_dat1           ),
	.i_rsv_resp                     ( s_frm_dat1           ),
									
	 .i_zj_en                       ( 0           ),  //zj回复使能
	 .i_RF_LCK                      ( 0           ),  //射频板时钟锁定状态
	 .i_adrx_LCK                    ( 0           ),  //ad发送本振时钟锁定状态
	 .i_adtx_LCK                    ( 0           ),  //ad接收本振射频板时钟锁定状态
	 .i_adpdclk_LCK                 ( 0           )   //ad接随路时钟锁定状态
    );	
	
	
    wire                s_passdata_en ;
	wire   [7:0]        s_passdata    ;
    wire 		        s_pass_rdy    ;//透传包读取开始	
	
    //////////////////////////////////////////////////////////	
	ad_frm_bypass ad_frm_bypass_inst(
	.i_clk_125M				    (i_Z_CLK		     ),	
	.i_clk_10M				    (i_Z_CLK		     ),	
	.i_rst					    (i_rst			     ),
	
//	.i_DANID					(i_DANID             ),						     
    .i_req_valid				(i_req_valid	     ),	//
    .i_req_data				    (i_req_data   	     ),	//

    .o_frame_done               (o_frame_done        ),
    .i_passdata_en              (s_passdata_en       ),
	.o_passdata                 (s_passdata          ),
    .o_pass_rdy       		    (s_pass_rdy          )	//透传包读取开始

    );	
	assign   s_passdata_en= s_pass_rdy;
	
	
	
	
	
	
	
	
	// localparam	COMD_YW			    =	8'h21			,	//  业务反馈包透传
				// COMD_SElCAL		    =	8'hf0			,   //  自检请求包
				// COMD_DANID			=	8'hf1			,	//  DANID 配置请求包
				// COMD_FREQCTRL		=	8'hf2			,	//  RF frequency control请求包
				// COMD_ANTISEL		    =	8'hf3			,	//  anti sel config请求包
				// COMD_WORKMODE   	    =	8'hf4			,	//  work mode control 请求包
				// COMD_AGC			    =	8'he0			,	//  AGC control 请求包
				// COMD_ADCESRC	        =	8'he1			,	//  ADC source control 请求包
				// COMD_REDUCT			=	8'he2			,	//  衰减控制请求包
				// COMD_UARTLOOP		=	8'he3			,	//  422串口回环使能请求包
				// COMD_RDBACKPAR		=	8'he4			;	//  下发回读参数请求包



	wire   [7:0]         s1_frm_len   = 8'd44            ;  //除帧头和帧尾的长度
    wire   [7:0]         s1_frm_dat1  = 8'h00            ;
    wire   [7:0]         s1_frm_dat2  = 8'h11            ;
    wire   [7:0]         s1_frm_dat3  = 8'h22            ;
    wire   [7:0]         s1_frm_dat4  = 8'h33            ;
    wire   [7:0]         s1_frm_dat5  = 8'h44            ;
    wire   [7:0]         s1_frm_dat6  = 8'h55            ;
    wire   [7:0]         s1_frm_dat7  = 8'h66            ;
    wire   [7:0]         s1_frm_dat8  = 8'h77            ;
    wire   [7:0]         s1_frm_dat9  = 8'h88            ;
	wire   [7:0]         s1_cmd_type  = 8'h42            ;
    reg				     s1_frame_en   		             ;	//一帧正确接收完成
	wire                 s1_data_en                      ;
	wire   [7:0]         s1_data                         ;
	
	
	
always@(posedge i_Z_CLK)
begin
    if(i_rst) 
		s1_frame_en    <= 1'b0;
	else if(cnt== 2000)
		s1_frame_en    <= 1'b1;
	else if(cnt== 9000)
		s1_frame_en    <= 1'b1;
	else  
	    s1_frame_en    <= 1'b0;
end 	


	
always@(posedge i_Z_CLK)
begin
    if(i_rst) 
		i_slot_tx_rdy    <= 1'b0;
	else if(cnt== 100)
		i_slot_tx_rdy    <= 1'b1;
	else if(cnt== 6000)
		i_slot_tx_rdy    <= 1'b1;
	else if(cnt== 8000)
		i_slot_tx_rdy    <= 1'b1;
	else if(cnt== 11000)
		i_slot_tx_rdy    <= 1'b1;
	else  
	    i_slot_tx_rdy    <= 1'b0;
end 	
	
    wire                               o_pass_tx_rdy               ;   //读综控使能标志，数据从i_ywdata_valid出来
    reg                                i_slot_tx_rdy               ;   //时隙要开始读包
    reg                                i_passdata_rdy              ;   //综控是否有可读包
    wire                               i_ywdata_valid  =1'b0       ;
    wire   [7:0]                       i_ywdata       =8'd0        ;
    wire 		                       i_pass_start   =1'b0   	   ;	//透传包读取开始
    wire 		                       i_pass_end     =1'b0  	   ;	//透传包读取结束
    wire                               o_syw_valid                 ;
    wire   [7:0]                       o_syw                       ;
    wire		                       o_syw_start      	       ;	//透传包读取开始
    wire		                       o_syw_end     		       ;	//透传包读取结束		

heart_frame heart_frame_inst(
	.i_clk      			    (i_Z_CLK		   ),	
	.i_rst					    (i_rst			   ),
    .uart_src_test			  	(1'b1              ),	//			
																	 
    .o_pass_tx_rdy              (o_pass_tx_rdy     ),   //读综控使能标志，数据从i_ywdata_valid出来
    .i_slot_tx_rdy              (i_slot_tx_rdy     ),   //时隙要开始读包
    .i_passdata_rdy             (o_passdata_rdy     ),   //综控是否有可读包
    .i_ywdata_valid             (o_ywdata_valid    ),
    .i_ywdata                   (o_ywdata          ),
    .i_pass_start     		    (o_pass_start      ),	//透传包读取开始
    .i_pass_end       		    (o_pass_end        ),	//透传包读取结束
	
    .o_syw_valid                (o_syw_valid       ),
    .o_syw                      (o_syw             ),
    .o_syw_start      		    (o_syw_start       ),	//透传包读取开始
    .o_syw_end     		        (o_syw_end         )	//透传包读取结束	
    );





	
frame_resp frame_resp_inst(
	.i_clk_125M				    (i_Z_CLK		   ),	
	.i_clk_10M				    (i_Z_CLK		   ),	
	.i_rst					    (i_rst			   ),
    .i_DANID			     	(8'h66	),	//				  
   // .i_DANID			     	(8'h06	),	//				  
   // .i_req_valid				(i_req_valid  	  ),	//
   // .i_req_data					(i_req_data		  ),	//
 .i_req_valid				(user_wr_valid  	  ),	//
    .i_req_data					(user_wr_data		  ),	//
    //rx  fpga parameter 					 
	.i_frm_len                  (s1_frm_len        ),  //除帧头和帧尾的长度
    .i_frm_dat1                 (s1_frm_dat1       ),
    .i_frm_dat2                 (s1_frm_dat2       ),
    .i_frm_dat3                 (s1_frm_dat3       ),
    .i_frm_dat4                 (s1_frm_dat4       ),
    .i_frm_dat5                 (s1_frm_dat5       ),
    .i_frm_dat6                 (s1_frm_dat6       ),
    .i_frm_dat7                 (s1_frm_dat7       ),
    .i_frm_dat8                 (s1_frm_dat8       ),
    .i_frm_dat9                 (s1_frm_dat9       ),
	.i_cmd_type                 (s1_cmd_type       ),
    .i_frame_en   		        (s1_frame_en       ),	//一帧正确接收完成
	//tx to rs422                                
	.o_data_en                  (s1_data_en        ),
	.o_data                     (s1_data           )

    );

////////////时隙仿真/////////////////////////////
wire          ms_slot_start  = 1'b1;	    //1: master 0: slave 
wire          slot_tx_rdy      ;
wire          pass_start       ;
wire          phy_dac_end      ;
wire          slot_txnrx       ;
wire          slot_enable      ;
wire          SW_CTRL          ;
wire          TR_SW            ; 
//time_slot time_slot_inst (
//	.i_clk			     	        (  i_Z_CLK           ),	//  100MHz
//	.i_rst					        (  i_rst             ),   //
//								 
//    .i_slot_start                   (  o_frame_done      ),   // as master slot enbale signal 
//    .o_tx_rdy                       (  slot_tx_rdy        ),   // mster tx enbale 
//	
//    ////9361 rx tx enbale 
//	.o_txnrx                        (   slot_txnrx        ),
//	.o_enable                       (   slot_enable       ),
//	////ad ouput  rx tx tri state sw
//	.o_sw_ctrl                      (   SW_CTRL           ),   // 0: rx   1: tx
//	////anti rx tx sw                                     
//	.o_tr_sw                        (   TR_SW             )    // 0: rx    1:tx 
//    );  

    time_slot time_slot_inst (
	.i_clk			     	        (  i_Z_CLK            ),	//  100MHz
	.i_rst					        (  i_rst              ),    //
								 
    .i_slot_start                   (  1'b1               ),    // as master slot enbale signal 
    .o_slot_txen                    (  o_slot_txen        ) ,   // mster tx enbale 
	.i_dac_start                    (  o_pass_start       ),
  //   .i_dac_end                      (  o_pass_end         ),
     .i_dac_end                      (  s1_frame_en         ),
    //9361 rx tx enbale 
	.o_txnrx                        (   slot_txnrx        ),
	.o_enable                       (   slot_enable       ),
	////ad ouput  rx tx tri state sw
	.o_sw_ctrl                      (   s_sw_ctrl         )   // 0: rx   1: tx
	////anti rx tx sw                                     
	//.o_tr_sw                        (   TR_SW             )    // 0: rx    1:tx 
    );  

wire         t_user_wr_valid;
wire[7:0]    t_user_wr_data ;
wire         test_data_rdy;
 frame_resp_par frame_resp_par_inst(
	.i_clk_125M				    (i_Z_CLK		   ),	
	.i_clk_10M				    (i_Z_CLK		   ),	
	.i_rst					    (i_rst			   ),

	.i_frm_len                  (s1_frm_len        ) ,  //除帧头和帧尾的长度
    .i_frm_dat1                 (s1_frm_dat1       ) ,
    .i_frm_dat2                 (s1_frm_dat2       ) ,
    .i_frm_dat3                 (s1_frm_dat3       ) ,
    .i_frm_dat4                 (s1_frm_dat4       ) ,
    .i_frm_dat5                 (s1_frm_dat5       ) ,
    .i_frm_dat6                 (s1_frm_dat6       ) ,
    .i_frm_dat7                 (s1_frm_dat7       ) ,
    .i_frm_dat8                 (s1_frm_dat8       ) ,
    .i_frm_dat9                 (s1_frm_dat9       ) ,
	.i_cmd_type                 (s1_cmd_type       ) ,
   // .i_frame_en   		        (o_slot_txen       ) ,	//一帧正确接收完成
    .i_frame_en   		        (s1_frame_en       ) ,	//一帧正确接收完成
  //  .i_frame_en   		        (1'b0       ) ,	//一帧正确接收完成
							 
    .i_data_en                  (t_user_wr_valid   ),
	.o_data                     (t_user_wr_data    ),
	//.o_frm_start                (pass_start        ),
	//.o_frm_start                (s1_frame_en        ),
    .o_data_rdy                 (test_data_rdy     )
    );	
assign  t_user_wr_valid =test_data_rdy;
assign  user_wr_valid  = t_user_wr_valid;
assign  user_wr_data   = t_user_wr_data;




  

	
endmodule


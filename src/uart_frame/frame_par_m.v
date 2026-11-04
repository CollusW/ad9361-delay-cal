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


module frame_par_m(
	input 	wire				i_clk    				,	
	input	wire				i_rst					,
	
	//pc to fpga 
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat1              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat2              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat3              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat4              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat5              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat6              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat7              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat8              ,
(*mark_debug="true"*)    input  wire   [7:0]         i_frm_dat9              ,
(*mark_debug="true"*)	 input  wire   [7:0]         i_cmd_type              ,
(*mark_debug="true"*)    input  wire			  	 i_frame_done			 ,	
                         input                       rev_ok                  , 	
	//ouput parameter control 
(*mark_debug="true"*)	output reg                  o_zj_en                 ,//自检请求包使能
(*mark_debug="true"*)	output reg    [31:0]        o_DANID                 ,//输出DAN的ID地址码
(*mark_debug="true"*)	output reg                  o_DANID_en              ,//输出DAN的ID地址码使能
(*mark_debug="true"*)	output reg    [15:0]        o_FTW                   ,//输出频点号
(*mark_debug="true"*)	output reg                  o_FTW_en                ,
(*mark_debug="true"*)	output reg    [7:0]         o_TR_SEL                ,//天线控制
(*mark_debug="true"*)	output reg                  o_TR_SEL_en             ,
(*mark_debug="true"*)	output reg    [7:0]         o_Mode                  ,//工作模式选择
(*mark_debug="true"*)	output reg                  o_Mode_en               ,	
(*mark_debug="true"*)	//AGC和MAGC情况下的区别
(*mark_debug="true"*)	output reg    [7:0]         o_SRC                   ,//0：正常信号源1：单音信号源 2：qpsk信号源
(*mark_debug="true"*)	output reg                  o_SRC_en                ,	
(*mark_debug="true"*)	output reg    [7:0]         o_AGC                   ,//AD9361的AGC控制
(*mark_debug="true"*)	output reg                  o_AGC_en                ,	
(*mark_debug="true"*)	output reg    [7:0]         o_ATT                   ,//AD9361输出的信号衰减
(*mark_debug="true"*)	output reg                  o_ATT_en                ,
(*mark_debug="true"*)	output reg    [7:0]         o_uart_loop             ,//422串口回环测试
(*mark_debug="true"*)	output reg                  o_uart_loop_en          ,		
(*mark_debug="true"*)	output reg    [7:0]         o_rsv                   ,//预留参数查询命令
(*mark_debug="true"*)	output reg                  o_rsv_en                ,		
												       														
	//////////////////////////////////////////////////////
    //fpga to pc 					 
	output reg   [7:0]          o_resp_frm_len          ,  
    output reg   [7:0]          o_resp_frm_dat1         ,
    output reg   [7:0]          o_resp_frm_dat2         ,
    output reg   [7:0]          o_resp_frm_dat3         ,
    output reg   [7:0]          o_resp_frm_dat4         ,
    output reg   [7:0]          o_resp_frm_dat5         ,
    output reg   [7:0]          o_resp_frm_dat6         ,
    output reg   [7:0]          o_resp_frm_dat7         ,
    output reg   [7:0]          o_resp_frm_dat8         ,
    output reg   [7:0]          o_resp_frm_dat9         ,
	output reg   [7:0]          o_resp_cmd_type         ,
    output reg		            o_resp_frame_en   	    ,		
    ///////////////////////////////////////////////////	
	//input parater to pc	
	//ouput parameter control 
	input    wire  [31:0]       i_DANID_resp            ,
	input    wire  [15:0]       i_ftw_resp              ,
	input    wire  [7 :0]       i_TR_SEL_resp           ,
	input    wire  [7 :0]       i_mode_resp             ,
	input    wire  [7 :0]       i_agc_resp              ,
	input    wire  [7 :0]       i_adsrc_resp            ,
	input    wire  [7 :0]       i_att_resp              ,
	input    wire  [7 :0]       i_loop_resp             ,
	input    wire  [15 :0]      i_rsv_resp              ,
							    
(*mark_debug="true"*)	input    wire               i_zj_en                 ,  //zj回复使能
(*mark_debug="true"*)	input    wire               i_RF_LCK                ,  //射频板时钟锁定状态
(*mark_debug="true"*)	input    wire               i_adrx_LCK              ,  //ad发送本振时钟锁定状态
(*mark_debug="true"*)	input    wire               i_adtx_LCK              ,  //ad接收本振射频板时钟锁定状态
(*mark_debug="true"*)	input    wire               i_adpdclk_LCK              //ad接随路时钟锁定状态
    );
	
////////////////////////pc下发的控制参数//////////////////////
(*mark_debug="true"*)reg              frame_done_r;

always@(posedge i_clk)
begin 
    if(i_rst)
	    frame_done_r  <= 1'b0;
    else 
	    frame_done_r  <= i_frame_done;
end 

				
always@(posedge i_clk)
begin 
    if(i_rst)begin 
                o_DANID             <= 0    ;	 //默认为0
                o_FTW               <= 16'd0;                      	
                o_TR_SEL            <= 8'd0 ;                                   	
                o_Mode              <= 8'd1 ;                                   	
                o_AGC               <= 8'd0 ;                                   	
                o_SRC               <= 8'd0 ;                                   	
                o_ATT               <= 8'd0 ;                                   	
                o_uart_loop         <= 8'd0 ;                                   	
                o_rsv               <= 8'd0 ;                                   	
                o_DANID_en          <= 1'b0 ; 		
                o_FTW_en            <= 1'b0 ; 		
                o_TR_SEL_en         <= 1'b0 ; 		
                o_Mode_en           <= 1'b0 ; 		
                o_SRC_en            <= 1'b0 ; 		
                o_AGC_en            <= 1'b0 ; 		
                o_ATT_en            <= 1'b0 ; 		
                o_uart_loop_en      <= 1'b0 ; 		
                o_rsv_en            <= 1'b0 ; 
				o_zj_en             <= 1'b0 ; 
    end else if(~frame_done_r&i_frame_done) 
	    case(i_cmd_type)
		8'hf0: begin                                                                    o_zj_en             <= 1'b1;  end 
		8'hf2: begin  o_DANID       <= {i_frm_dat1,i_frm_dat2,i_frm_dat3,i_frm_dat4};   o_DANID_en          <= 1'b1;  end 
		8'hf4: begin  o_FTW         <= {i_frm_dat1,i_frm_dat2};                         o_FTW_en            <= 1'b1;  end 
		8'hf6: begin  o_TR_SEL      <= i_frm_dat1;                                      o_TR_SEL_en         <= 1'b1;  end //选择输出昨天线还是右天线 0:切0  1：切1
		8'hf8: begin  o_Mode        <= i_frm_dat1;                                      o_Mode_en           <= 1'b1;  end //0：低功耗，1 正常 2 常收 3 常发
		8'he0: begin  o_AGC         <= i_frm_dat1;                                      o_AGC_en            <= 1'b1;  end //0：低功耗，1 正常 2 常收 3 常发
		8'he2: begin  o_SRC         <= i_frm_dat1;                                      o_SRC_en            <= 1'b1;  end //0：正常信号源1：单音信号源 2：qpsk信号源
		8'he4: begin  o_ATT         <= i_frm_dat1;                                      o_ATT_en            <= 1'b1;  end //0：不衰减   其他： 0.5db*m
		8'he6: begin  o_uart_loop   <= i_frm_dat1;                                      o_uart_loop_en      <= 1'b1;  end //422 loop test  
		8'he8: begin  o_rsv         <= i_frm_dat1;                                      o_rsv_en            <= 1'b1;  end //预留参数查询命令
        default: begin 
                o_DANID_en          <= 1'b0; 		
                o_FTW_en            <= 1'b0; 		
                o_TR_SEL_en         <= 1'b0; 		
                o_Mode_en           <= 1'b0; 		
                o_AGC_en            <= 1'b0; 		
                o_SRC_en            <= 1'b0; 		
                o_ATT_en            <= 1'b0; 		
                o_uart_loop_en      <= 1'b0; 		
                o_rsv_en            <= 1'b0; 
                o_zj_en             <= 1'b0 ; 		  		
		end
		endcase
   else  begin 
                o_DANID_en          <= 1'b0; 		
                o_FTW_en            <= 1'b0; 		
                o_TR_SEL_en         <= 1'b0; 		
                o_Mode_en           <= 1'b0; 		
                o_AGC_en            <= 1'b0; 
                o_SRC_en            <= 1'b0; 				
                o_ATT_en            <= 1'b0; 		
                o_uart_loop_en      <= 1'b0; 		
                o_rsv_en            <= 1'b0; 	
				o_zj_en             <= 1'b0 ; 
   end
end 	
////////////////////////pc下发的控制参数end//////////////////////
/////////////////////////////////////////////////////////////////

	localparam	CMD_YW			    =	8'h42		,	//  业务反馈包透传               //8'h41	
				CMD_SElCAL		    =	8'hf1		,   //  自检请求包                   //8'hf0	
				CMD_DANID			=	8'hf3		,	//  DANID 配置请求包             //8'hf2	
				CMD_FREQCTRL		=	8'hf5		,	//  RF frequency control请求包   //8'hf4	
				CMD_ANTISEL		    =	8'hf7		,	//  anti sel config请求包        //8'hf6	
				CMD_WORKMODE   	    =	8'hf9		,	//  work mode control 请求包     //8'hf8	
				CMD_AGC			    =	8'he1		,	//  AGC control 请求包           //8'he0	
				CMD_ADCESRC	        =	8'he3		,	//  ADC source control 请求包    //8'he2	
				CMD_REDUCT			=	8'he5		,	//  衰减控制请求包               //8'he4	
				CMD_UARTLOOP		=	8'he7		,	//  422串口回环使能请求包        //8'he6	
				CMD_RDBACKPAR		=	8'he9		;	//  下发回读参数请求包           //8'he8	
//type_resp
(*mark_debug="true"*)reg[7:0]         type_resp;
(*mark_debug="true"*)reg              done_r; 
(*mark_debug="true"*)reg[3:0]         done_dly; 
(*mark_debug="true"*)reg              zj_en_r;
always@(posedge i_clk)
begin 
    if(i_rst)begin 
	    type_resp  <= 8'd0;
		done_r     <= 1'b0;
		zj_en_r    <= 1'b0;
    end else begin 
		zj_en_r    <= i_zj_en;
	    if(~frame_done_r&i_frame_done) begin 
	        type_resp  <= i_cmd_type+ 1'b1;
			done_r     <= 1'b1; 
		end else begin 
		    type_resp  <= type_resp;
			done_r     <= 1'b0; 
	    end 
    end 
end 

always@(posedge i_clk)
begin 
    if(i_rst)begin 
		done_dly     <= 4'd0;
    end else begin 
	    done_dly     <= {done_dly[2:0],done_r};
    end 
end 

always@(posedge i_clk)
begin 
    if(i_rst)begin
	    o_resp_frm_len   <= 8'd10;
        o_resp_frm_dat1  <= 8'd0 ;
        o_resp_frm_dat2  <= 8'd0 ;
        o_resp_frm_dat3  <= 8'd0 ;
        o_resp_frm_dat4  <= 8'd0 ;
        o_resp_frm_dat5  <= 8'd0 ;
        o_resp_frm_dat6  <= 8'd0 ;
        o_resp_frm_dat7  <= 8'd0 ;
        o_resp_frm_dat8  <= 8'd0 ;
        o_resp_frm_dat9  <= 8'd0 ;
        o_resp_cmd_type  <= 8'd0 ;
        o_resp_frame_en  <= 1'b0 ;
    end else 
	    case(type_resp)    //	自检请求包
        CMD_SElCAL   :    begin    
		                      if(~zj_en_r&i_zj_en)begin 
                                  o_resp_frm_dat1  <= {4'd0,i_adpdclk_LCK,i_RF_LCK,i_adtx_LCK,i_adrx_LCK} ;	
								  o_resp_frm_dat2  <= rev_ok ;	
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;
                                  o_resp_cmd_type  <= CMD_SElCAL ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 
		                  end 
        CMD_DANID    :    begin   
		                      if(done_dly[3])begin 
                                // o_resp_frm_dat1  <= i_DANID_resp[31:24] ;	
                                // o_resp_frm_dat2  <= i_DANID_resp[23:16] ;	
                                // o_resp_frm_dat3  <= i_DANID_resp[15:8 ] ;	
                                // o_resp_frm_dat4  <= i_DANID_resp[7:0  ] ;	
                                  o_resp_frm_dat1  <= i_DANID_resp[7:0  ] ;	
                                  o_resp_frm_dat2  <= i_DANID_resp[15:8 ] ;	
                                  o_resp_frm_dat3  <= i_DANID_resp[23:16] ;	
                                  o_resp_frm_dat4  <= i_DANID_resp[31:24] ;	
								  o_resp_frm_dat5  <= rev_ok ;	
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;
                                  o_resp_cmd_type  <= CMD_DANID ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 		
		                  end 		
        CMD_FREQCTRL :    begin 
		                      if(done_dly[3])begin 	
                              //    o_resp_frm_dat1  <= i_ftw_resp[15:8 ] ;	
                              //    o_resp_frm_dat2  <= i_ftw_resp[7:0  ] ;
                                  o_resp_frm_dat1  <= i_ftw_resp[7:0  ] ;	
                                  o_resp_frm_dat2  <= i_ftw_resp[15:8 ] ;
								  o_resp_frm_dat3  <= rev_ok ;		
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_FREQCTRL ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 			
		                  end 		
        CMD_ANTISEL  :    begin           //天线选择 
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_TR_SEL_resp ;	
								  o_resp_frm_dat2  <= rev_ok ;	
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;							
                                  o_resp_cmd_type  <= CMD_ANTISEL ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 		
		                  end 
        CMD_WORKMODE :    begin    
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_mode_resp ;	
								  o_resp_frm_dat2  <= rev_ok ;	
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_WORKMODE ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 	
		                  end 
        CMD_AGC :        begin    
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_agc_resp ;	
								  o_resp_frm_dat2  <= rev_ok ;	
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_AGC ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 	
		                  end 
        CMD_ADCESRC  :    begin  
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_adsrc_resp ;
								  o_resp_frm_dat2  <= rev_ok ;		
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_ADCESRC ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 			
		                  end 
        CMD_REDUCT   :    begin  //衰减控制反馈包
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_att_resp ;
								  o_resp_frm_dat2  <= rev_ok ;
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_REDUCT ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end 		
		                  end 
        CMD_UARTLOOP :    begin  
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_loop_resp ;	
								  o_resp_frm_dat2  <= rev_ok ;	
								  o_resp_frm_dat3  <= 8'd0 ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								
                                  o_resp_cmd_type  <= CMD_UARTLOOP ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end		
		                  end 
        CMD_RDBACKPAR:    begin  //预留参数查询反馈
		                      if(done_dly[3])begin 	
                                  o_resp_frm_dat1  <= i_rsv_resp[15:8] ;	
								  o_resp_frm_dat2  <= i_rsv_resp[7:0];	
								  o_resp_frm_dat3  <= rev_ok ;
								  o_resp_frm_dat4  <= 8'd0 ;
								  o_resp_frm_dat5  <= 8'd0 ;
								  o_resp_frm_dat6  <= 8'd0 ;
								  o_resp_frm_dat7  <= 8'd0 ;
								  o_resp_frm_dat8  <= 8'd0 ;
								  o_resp_frm_dat9  <= 8'd0 ;								  
                                  o_resp_cmd_type  <= CMD_RDBACKPAR ;
                                  o_resp_frame_en  <= 1'b1 ;								 
						      end else begin  
							      o_resp_frame_en  <= 1'b0 ;	 
							  end				
		                  end 		
        default :  begin 
	                   o_resp_frm_len   <= 8'd10;
                       o_resp_frm_dat1  <= 8'd0 ;
                       o_resp_frm_dat2  <= 8'd0 ;
                       o_resp_frm_dat3  <= 8'd0 ;
                       o_resp_frm_dat4  <= 8'd0 ;
                       o_resp_frm_dat5  <= 8'd0 ;
                       o_resp_frm_dat6  <= 8'd0 ;
                       o_resp_frm_dat7  <= 8'd0 ;
                       o_resp_frm_dat8  <= 8'd0 ;
                       o_resp_frm_dat9  <= 8'd0 ;
                       o_resp_cmd_type  <= 8'd0 ;
                       o_resp_frame_en  <= 1'b0 ;
		           end 
	   endcase 						  
end 
endmodule
